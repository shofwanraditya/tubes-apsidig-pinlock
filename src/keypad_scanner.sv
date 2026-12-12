// ============================================================================
// keypad_scanner.sv
// Pemindai keypad matriks 4x4 dengan debouncing berbasis FSM.
//
// Baris (kp_row_n) digerakkan aktif rendah satu per satu setiap tick 1 ms.
// Kolom (kp_col_n) dibaca aktif rendah (pull-up eksternal/di wrapper).
// Satu tombol yang ditekan stabil selama DEB_MS menghasilkan satu pulsa
// key_valid beserta key_code; tombol harus dilepas stabil selama DEB_MS
// sebelum penekanan berikutnya dapat diterima (tidak ada auto-repeat).
//
// Tata letak keypad dan kode tombol:
//   baris 0 :  1  2  3  A        kode digit 0..9 = nilai digit
//   baris 1 :  4  5  6  B        A=10, B=11, C=12, D=13
//   baris 2 :  7  8  9  C        * =14, # =15
//   baris 3 :  *  0  #  D
// ============================================================================
module keypad_scanner #(
    parameter int unsigned DEB_MS = 20             // waktu debounce (ms)
) (
    input  logic       clk,        // clock sistem
    input  logic       rst_n,      // reset asinkron aktif rendah
    input  logic       tick_ms,    // pulsa enable 1 ms dari tick_gen
    input  logic [3:0] kp_col_n,   // kolom keypad (asinkron, aktif rendah)
    output logic [3:0] kp_row_n,   // penggerak baris keypad (aktif rendah)
    output logic       key_valid,  // pulsa 1 siklus saat tombol sah diterima
    output logic [3:0] key_code    // kode tombol yang diterima
);

    // ------------------------------------------------------------------
    // State FSM pemindai
    // ------------------------------------------------------------------
    typedef enum logic [1:0] {
        SC_SCAN     = 2'd0,   // memindai baris satu per satu
        SC_DEBOUNCE = 2'd1,   // menunggu tekanan stabil DEB_MS
        SC_HELD     = 2'd2,   // tombol sedang ditahan
        SC_RELEASE  = 2'd3    // menunggu pelepasan stabil DEB_MS
    } sc_state_t;

    localparam int unsigned DEB_W = (DEB_MS > 1) ? $clog2(DEB_MS + 1) : 1;

    sc_state_t        state_q, state_d;
    logic [1:0]       row_q,   row_d;     // indeks baris aktif
    logic [3:0]       col_lat_q, col_lat_d; // pola kolom yang ditangkap
    logic [DEB_W-1:0] deb_q,   deb_d;     // penghitung debounce (ms)
    logic             valid_d;
    logic [3:0]       code_d;

    // ------------------------------------------------------------------
    // Sinkronisasi 2 flip-flop untuk input kolom yang asinkron
    // ------------------------------------------------------------------
    logic [3:0] col_meta_q, col_sync_q;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            col_meta_q <= 4'hF;
            col_sync_q <= 4'hF;
        end else begin
            col_meta_q <= kp_col_n;
            col_sync_q <= col_meta_q;
        end
    end

    logic col_any;      // ada kolom yang aktif (rendah)
    logic col_single;   // tepat satu kolom aktif
    assign col_any    = (col_sync_q != 4'hF);
    assign col_single = (col_lat_q == 4'b1110) || (col_lat_q == 4'b1101) ||
                        (col_lat_q == 4'b1011) || (col_lat_q == 4'b0111);

    // ------------------------------------------------------------------
    // Konversi (baris, kolom) -> kode tombol (logika kombinasional murni)
    // ------------------------------------------------------------------
    function automatic logic [3:0] decode_key(input logic [1:0] row,
                                              input logic [3:0] col_n);
        logic [1:0] c;
        logic [3:0] k;
        case (col_n)
            4'b1110: c = 2'd0;
            4'b1101: c = 2'd1;
            4'b1011: c = 2'd2;
            default: c = 2'd3;
        endcase
        case ({row, c})
            4'b00_00: k = 4'd1;   4'b00_01: k = 4'd2;
            4'b00_10: k = 4'd3;   4'b00_11: k = 4'd10;
            4'b01_00: k = 4'd4;   4'b01_01: k = 4'd5;
            4'b01_10: k = 4'd6;   4'b01_11: k = 4'd11;
            4'b10_00: k = 4'd7;   4'b10_01: k = 4'd8;
            4'b10_10: k = 4'd9;   4'b10_11: k = 4'd12;
            4'b11_00: k = 4'd14;  4'b11_01: k = 4'd0;
            4'b11_10: k = 4'd15;  default:  k = 4'd13;
        endcase
        decode_key = k;
    endfunction

    // ------------------------------------------------------------------
    // Logika next-state (kombinasional)
    // ------------------------------------------------------------------
    always_comb begin
        state_d   = state_q;
        row_d     = row_q;
        col_lat_d = col_lat_q;
        deb_d     = deb_q;
        valid_d   = 1'b0;
        code_d    = key_code;

        case (state_q)
            SC_SCAN: begin
                if (tick_ms) begin
                    if (col_any) begin
                        // Ada kolom aktif pada baris ini: mulai debounce
                        state_d   = SC_DEBOUNCE;
                        col_lat_d = col_sync_q;
                        deb_d     = '0;
                    end else begin
                        // Tidak ada tombol: pindah ke baris berikutnya
                        row_d = row_q + 2'd1;
                    end
                end
            end

            SC_DEBOUNCE: begin
                if (col_sync_q != col_lat_q) begin
                    // Pola berubah (bouncing/dilepas): kembali memindai
                    state_d = SC_SCAN;
                end else if (tick_ms) begin
                    if (deb_q == DEB_W'(DEB_MS - 1)) begin
                        // Stabil cukup lama: tombol diterima jika tunggal
                        state_d = SC_HELD;
                        valid_d = col_single;
                        code_d  = decode_key(row_q, col_lat_q);
                    end else begin
                        deb_d = deb_q + 1'b1;
                    end
                end
            end

            SC_HELD: begin
                if (!col_any) begin
                    // Semua kolom tinggi: mulai debounce pelepasan
                    state_d = SC_RELEASE;
                    deb_d   = '0;
                end
            end

            SC_RELEASE: begin
                if (col_any) begin
                    // Masih terdeteksi tekanan (bouncing): tetap ditahan
                    state_d = SC_HELD;
                end else if (tick_ms) begin
                    if (deb_q == DEB_W'(DEB_MS - 1)) begin
                        state_d = SC_SCAN;
                    end else begin
                        deb_d = deb_q + 1'b1;
                    end
                end
            end

            default: state_d = SC_SCAN;
        endcase
    end

    // ------------------------------------------------------------------
    // Register state dan keluaran
    // ------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_q   <= SC_SCAN;
            row_q     <= 2'd0;
            col_lat_q <= 4'hF;
            deb_q     <= '0;
            key_valid <= 1'b0;
            key_code  <= 4'd0;
        end else begin
            state_q   <= state_d;
            row_q     <= row_d;
            col_lat_q <= col_lat_d;
            deb_q     <= deb_d;
            key_valid <= valid_d;
            key_code  <= code_d;
        end
    end

    // Baris aktif digerakkan rendah, baris lain tinggi
    assign kp_row_n = ~(4'b0001 << row_q);

endmodule
