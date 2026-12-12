// ============================================================================
// de1soc_pin_lock_top.sv
// Wrapper FPGA khusus board Terasic DE1-SoC (Cyclone V 5CSEMA5F31C6).
// Semua hal yang spesifik board/vendor ada di sini, BUKAN di core:
//   - clock 50 MHz dari CLOCK_50 (tidak perlu PLL)
//   - sinkronisasi reset dari tombol KEY[0]
//   - pin keypad di header GPIO_0 (baris open-drain, kolom dengan pull-up
//     internal yang diatur di .qsf)
//   - tampilan 7-segment HEX5..HEX0 dan LED LEDR
//   - keluaran relay/solenoid dan buzzer di GPIO_0
//
// Sambungan keypad 4x4 (lihat docs/panduan_fpga_de1soc.md):
//   GPIO_0[0..3] = baris R1..R4, GPIO_0[4..7] = kolom C1..C4
//   GPIO_0[8]    = relay/solenoid (aktif tinggi), GPIO_0[9] = buzzer
// ============================================================================
module de1soc_pin_lock_top (
    input  logic       CLOCK_50,
    input  logic [3:0] KEY,        // KEY[0] = reset (aktif rendah)
    output logic [9:0] LEDR,
    output logic [6:0] HEX0,
    output logic [6:0] HEX1,
    output logic [6:0] HEX2,
    output logic [6:0] HEX3,
    output logic [6:0] HEX4,
    output logic [6:0] HEX5,
    inout  wire  [9:0] GPIO_0
);

    // ---------------- Reset: async assert, sync deassert ----------------
    logic [1:0] rst_sync_q;
    always_ff @(posedge CLOCK_50 or negedge KEY[0]) begin
        if (!KEY[0]) rst_sync_q <= 2'b00;
        else         rst_sync_q <= {rst_sync_q[0], 1'b1};
    end
    logic rst_n;
    assign rst_n = rst_sync_q[1];

    // ---------------- Instansiasi core portable ----------------
    logic [3:0] kp_row_n, kp_col_n;
    logic       unlock, alarm, error, key_valid;
    logic [2:0] state, entry_cnt;
    logic [1:0] tries;
    logic [3:0] key_code;

    pin_lock_core #(
        .CLK_FREQ_HZ (50_000_000),
        .PIN_LEN     (4),
        .DEFAULT_PIN (16'h1234),
        .MAX_TRIES   (3),
        .DEB_MS      (20),
        .ENTRY_TO_MS (10_000),
        .UNLOCK_MS   (5_000),
        .ERR_MS      (1_500),
        .LOCK_MS     (30_000),
        .USE_SHA256  (1'b1)        // PIN disimpan sebagai hash SHA-256
    ) u_core (
        .clk       (CLOCK_50),
        .rst_n     (rst_n),
        .kp_row_n  (kp_row_n),
        .kp_col_n  (kp_col_n),
        .unlock    (unlock),
        .alarm     (alarm),
        .error     (error),
        .state     (state),
        .entry_cnt (entry_cnt),
        .tries     (tries),
        .key_valid (key_valid),
        .key_code  (key_code)
    );

    // ---------------- I/O keypad ----------------
    // Baris open-drain: hanya ditarik 0, selain itu high-Z, sehingga dua
    // tombol yang ditekan bersamaan tidak membuat hubung-singkat antar baris.
    genvar gi;
    generate
        for (gi = 0; gi < 4; gi++) begin : g_row
            assign GPIO_0[gi] = kp_row_n[gi] ? 1'bz : 1'b0;
        end
    endgenerate
    assign GPIO_0[7:4] = 4'bzzzz;          // kolom = input
    assign kp_col_n    = GPIO_0[7:4];

    // ---------------- Aktuator ----------------
    assign GPIO_0[8] = unlock;             // relay / solenoid
    assign GPIO_0[9] = alarm;              // buzzer

    // ---------------- LED ----------------
    // Penanda tombol diterima diperpanjang ~0,17 s agar terlihat
    logic [22:0] kv_stretch_q;
    always_ff @(posedge CLOCK_50 or negedge rst_n) begin
        if (!rst_n)             kv_stretch_q <= '0;
        else if (key_valid)     kv_stretch_q <= '1;
        else if (|kv_stretch_q) kv_stretch_q <= kv_stretch_q - 1'b1;
    end

    assign LEDR[0]   = unlock;
    assign LEDR[1]   = error;
    assign LEDR[2]   = alarm;
    assign LEDR[3]   = |kv_stretch_q;
    assign LEDR[6:4] = state;
    assign LEDR[8:7] = tries;
    assign LEDR[9]   = 1'b0;

    // ---------------- Tampilan 7-segment ----------------
    // Pola segmen aktif tinggi {g,f,e,d,c,b,a}; dibalik karena HEX DE1-SoC
    // aktif rendah.
    localparam logic [6:0] SEG_BLANK = 7'b0000000;
    localparam logic [6:0] SEG_DASH  = 7'b1000000;   // digit sudah diisi
    localparam logic [6:0] SEG_UNDER = 7'b0001000;   // digit belum diisi
    localparam logic [6:0] SEG_P     = 7'b1110011;
    localparam logic [6:0] SEG_N     = 7'b1010100;
    localparam logic [6:0] SEG_O     = 7'b0111111;
    localparam logic [6:0] SEG_E     = 7'b1111001;
    localparam logic [6:0] SEG_R     = 7'b1010000;
    localparam logic [6:0] SEG_L     = 7'b0111000;
    localparam logic [6:0] SEG_C     = 7'b0111001;
    localparam logic [6:0] SEG_S     = 7'b1101101;

    function automatic logic [6:0] seg_digit(input logic [3:0] d);
        case (d)
            4'd0: seg_digit = 7'b0111111;  4'd1: seg_digit = 7'b0000110;
            4'd2: seg_digit = 7'b1011011;  4'd3: seg_digit = 7'b1001111;
            4'd4: seg_digit = 7'b1100110;  4'd5: seg_digit = 7'b1101101;
            4'd6: seg_digit = 7'b1111101;  4'd7: seg_digit = 7'b0000111;
            4'd8: seg_digit = 7'b1111111;  4'd9: seg_digit = 7'b1101111;
            default: seg_digit = SEG_BLANK;
        endcase
    endfunction

    // Digit PIN disamarkan: '-' untuk yang sudah diisi, '_' untuk sisa
    function automatic logic [6:0] seg_mask(input logic [2:0] cnt, input logic [2:0] pos);
        seg_mask = (cnt > pos) ? SEG_DASH : SEG_UNDER;
    endfunction

    logic [6:0] h5, h4, h3, h2, h1, h0;
    always_comb begin
        {h5, h4, h3, h2, h1, h0} = {6{SEG_BLANK}};
        case (state)
            3'd0, 3'd1, 3'd2, 3'd7: begin  // IDLE/ENTRY/CHECK/HASH: "P ----"
                h5 = SEG_P;
                h3 = seg_mask(entry_cnt, 3'd0);
                h2 = seg_mask(entry_cnt, 3'd1);
                h1 = seg_mask(entry_cnt, 3'd2);
                h0 = seg_mask(entry_cnt, 3'd3);
            end
            3'd3: begin                  // UNLOCKED: "OPEn"
                h5 = SEG_O; h4 = SEG_P; h3 = SEG_E; h2 = SEG_N;
            end
            3'd4: begin                  // WRONG: "Err  n" (n = jumlah salah)
                h5 = SEG_E; h4 = SEG_R; h3 = SEG_R;
                h0 = seg_digit({2'b00, tries});
            end
            3'd5: begin                  // LOCKOUT: "LOC"
                h5 = SEG_L; h4 = SEG_O; h3 = SEG_C;
            end
            3'd6: begin                  // SET_PIN: "S ----"
                h5 = SEG_S;
                h3 = seg_mask(entry_cnt, 3'd0);
                h2 = seg_mask(entry_cnt, 3'd1);
                h1 = seg_mask(entry_cnt, 3'd2);
                h0 = seg_mask(entry_cnt, 3'd3);
            end
            default: begin
                h5 = SEG_E;
            end
        endcase
    end

    assign HEX5 = ~h5;
    assign HEX4 = ~h4;
    assign HEX3 = ~h3;
    assign HEX2 = ~h2;
    assign HEX1 = ~h1;
    assign HEX0 = ~h0;

    // Sinyal yang tidak dipakai di tampilan
    logic unused;
    assign unused = ^{KEY[3:1], key_code};

endmodule
