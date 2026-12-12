// ============================================================================
// pin_lock_core_tb.sv
// Testbench self-checking untuk pin_lock_core.
//
//  - Membaca test vector dari golden model Python (tb/vectors/*.txt)
//  - Model keypad 4x4 perilaku: menarik kolom rendah ketika baris tombol
//    yang ditekan sedang digerakkan rendah, lengkap dengan bouncing kontak
//  - Membandingkan state, jumlah digit, dan jumlah salah setelah setiap
//    operasi, serta memeriksa satu pulsa key_valid per penekanan
//  - Mencatat cakupan (coverage) state dan transisi FSM utama serta FSM
//    pemindai keypad, lalu mencetak PASS/FAIL
//
// Parameter waktu DUT diperkecil agar simulasi cepat; nilainya harus sama
// dengan SIM_PARAMS di tb/golden/pin_lock_model.py.
// ============================================================================
`timescale 1us/1ns

module pin_lock_core_tb;

    // ---------------- Parameter simulasi ----------------
    localparam int CLK_FREQ_HZ = 20_000;            // 1 ms = 20 siklus
    localparam real CLK_PER_US = 1_000_000.0 / CLK_FREQ_HZ;
    localparam int HOLD_MS     = 25;                 // sama dengan model
    localparam int GAP_MS      = 25;
    // 1 = PIN disimpan sebagai hash SHA-256, 0 = PIN disimpan langsung.
    // Ganti dari luar: iverilog -Ppin_lock_core_tb.USE_SHA256=0, vsim -gUSE_SHA256=0
    parameter bit  USE_SHA256  = 1'b1;

    // ---------------- Sinyal DUT ----------------
    logic       clk = 1'b0;
    logic       rst_n = 1'b0;
    logic [3:0] kp_row_n;
    logic [3:0] kp_col_n;
    logic       unlock, alarm, error, key_valid;
    logic [2:0] state, entry_cnt;
    logic [1:0] tries;
    logic [3:0] key_code;

    always #(CLK_PER_US / 2.0) clk = ~clk;

    pin_lock_core #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .PIN_LEN     (4),
        .DEFAULT_PIN (16'h1234),
        .MAX_TRIES   (3),
        .DEB_MS      (5),
        .ENTRY_TO_MS (400),
        .UNLOCK_MS   (300),
        .ERR_MS      (150),
        .LOCK_MS     (600),
        .USE_SHA256  (USE_SHA256)
    ) dut (
        .clk       (clk),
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

    // ---------------- Model keypad ----------------
    // Peta kode tombol -> (baris, kolom), sama dengan keypad_scanner
    logic [3:0] key_sel  = 4'd0;   // tombol yang sedang ditekan
    logic       contact  = 1'b0;   // 1 = kontak tertutup
    logic [1:0] key_row, key_col;

    always_comb begin
        case (key_sel)
            4'd1:  {key_row, key_col} = {2'd0, 2'd0};
            4'd2:  {key_row, key_col} = {2'd0, 2'd1};
            4'd3:  {key_row, key_col} = {2'd0, 2'd2};
            4'd10: {key_row, key_col} = {2'd0, 2'd3};
            4'd4:  {key_row, key_col} = {2'd1, 2'd0};
            4'd5:  {key_row, key_col} = {2'd1, 2'd1};
            4'd6:  {key_row, key_col} = {2'd1, 2'd2};
            4'd11: {key_row, key_col} = {2'd1, 2'd3};
            4'd7:  {key_row, key_col} = {2'd2, 2'd0};
            4'd8:  {key_row, key_col} = {2'd2, 2'd1};
            4'd9:  {key_row, key_col} = {2'd2, 2'd2};
            4'd12: {key_row, key_col} = {2'd2, 2'd3};
            4'd14: {key_row, key_col} = {2'd3, 2'd0};
            4'd0:  {key_row, key_col} = {2'd3, 2'd1};
            4'd15: {key_row, key_col} = {2'd3, 2'd2};
            default: {key_row, key_col} = {2'd3, 2'd3};
        endcase
        kp_col_n = 4'hF;   // pull-up
        if (contact && !kp_row_n[key_row]) kp_col_n[key_col] = 1'b0;
    end

    // ---------------- Pencatat key_valid ----------------
    int        kv_count = 0;
    logic [3:0] kv_last;
    always @(posedge clk) if (key_valid) begin
        kv_count <= kv_count + 1;
        kv_last  <= key_code;
    end

    // ---------------- Coverage FSM ----------------
    bit        st_seen  [0:7];
    bit        arc_seen [0:7][0:7];
    bit        sc_seen  [0:3];
    logic [2:0] st_prev = 3'd0;
    always @(posedge clk) if (rst_n) begin
        st_seen[state] <= 1'b1;
        sc_seen[dut.u_scan.state_q] <= 1'b1;
        if (state != st_prev) arc_seen[st_prev][state] <= 1'b1;
        st_prev <= state;
    end

    // ---------------- Tugas bantu ----------------
    task automatic wait_ms(input int ms);
        repeat (ms * (CLK_FREQ_HZ / 1000)) @(posedge clk);
    endtask

    // Tekan tombol k dengan bouncing kontak di awal dan akhir
    task automatic press(input logic [3:0] k);
        key_sel = k;
        repeat (8) begin
            contact = ~contact;
            repeat ($urandom_range(1, 4)) @(posedge clk);
        end
        contact = 1'b1;
        wait_ms(HOLD_MS - 1);
        repeat (6) begin
            contact = ~contact;
            repeat ($urandom_range(1, 3)) @(posedge clk);
        end
        contact = 1'b0;
        wait_ms(GAP_MS - 1);
    endtask

    // ---------------- Urutan uji utama ----------------
    int  fd, n, op, arg, e_st, e_cnt, e_tries, rc;
    int  pass_cnt = 0, fail_cnt = 0, kv_before;
    reg [8*256-1:0] vec_file;

    function automatic string sname(input int s);
        case (s)
            0: sname = "IDLE";     1: sname = "ENTRY";   2: sname = "CHECK";
            3: sname = "UNLOCKED"; 4: sname = "WRONG";   5: sname = "LOCKOUT";
            6: sname = "SET_PIN";  7: sname = "HASH";    default: sname = "?";
        endcase
    endfunction

    int st_hit = 0, arc_hit = 0, sc_hit = 0;

    // Periksa satu transisi legal FSM utama sudah pernah terjadi
    task automatic cover_arc(input int a, input int b);
        if (arc_seen[a][b]) arc_hit++;
        else $display("COVERAGE: transisi %0s -> %0s tidak tercapai", sname(a), sname(b));
    endtask

    task automatic check(input bit cond, input string what, input int idx);
        if (cond) pass_cnt++;
        else begin
            fail_cnt++;
            $display("FAIL vektor %0d: %s (t=%0t)", idx, what, $time);
        end
    endtask

    initial begin
        if (!$test$plusargs("nodump")) begin
            $dumpfile("pin_lock_core_tb.vcd");
            $dumpvars(1, pin_lock_core_tb.dut);
            $dumpvars(1, pin_lock_core_tb.dut.u_ctrl);
            $dumpvars(1, pin_lock_core_tb.dut.u_scan);
            $dumpvars(1, pin_lock_core_tb.dut.u_dp);
        end

        if (!$value$plusargs("VEC=%s", vec_file))
            vec_file = "../tb/vectors/pin_lock_vectors.txt";
        fd = $fopen(vec_file, "r");
        if (fd == 0) begin
            $display("FAIL: berkas vektor tidak ditemukan: %0s", vec_file);
            $finish;
        end
        rc = $fscanf(fd, "%d\n", n);

        // Reset dan pemeriksaan nilai awal
        repeat (10) @(posedge clk);
        check(state == 3'd0 && unlock == 1'b0 && alarm == 1'b0 &&
              entry_cnt == 3'd0 && tries == 2'd0 && kp_row_n == 4'b1110,
              "nilai reset", -1);
        rst_n = 1'b1;
        wait_ms(5);

        for (int i = 0; i < n; i++) begin
            rc = $fscanf(fd, "%d %d %d %d %d\n", op, arg, e_st, e_cnt, e_tries);
            kv_before = kv_count;
            if (op == 0) begin
                press(arg[3:0]);
                check(kv_count == kv_before + 1,
                      $sformatf("jumlah key_valid %0d, harus 1", kv_count - kv_before), i);
                check(kv_last == arg[3:0],
                      $sformatf("key_code %0d, harus %0d", kv_last, arg), i);
            end else begin
                wait_ms(arg);
                check(kv_count == kv_before, "key_valid muncul tanpa tekanan", i);
            end
            check(state == e_st[2:0],
                  $sformatf("state %0s, harus %0s", sname(state), sname(e_st)), i);
            check(entry_cnt == e_cnt[2:0],
                  $sformatf("entry_cnt %0d, harus %0d", entry_cnt, e_cnt), i);
            check(tries == e_tries[1:0],
                  $sformatf("tries %0d, harus %0d", tries, e_tries), i);
            check(unlock == (e_st == 3) && alarm == (e_st == 5) && error == (e_st == 4),
                  "keluaran unlock/alarm/error tidak sesuai state", i);
        end
        $fclose(fd);

        // Laporan coverage: 8 state, 15 transisi legal, 4 state scanner
        for (int s = 0; s < 8; s++) st_hit += st_seen[s];
        for (int s = 0; s < 4; s++) sc_hit += sc_seen[s];
        cover_arc(0, 1);  cover_arc(1, 0);  cover_arc(1, 7);  cover_arc(7, 2);
        cover_arc(7, 0);  cover_arc(2, 3);  cover_arc(2, 4);  cover_arc(2, 5);
        cover_arc(4, 0);  cover_arc(5, 0);  cover_arc(3, 0);  cover_arc(3, 6);
        cover_arc(6, 0);  cover_arc(6, 3);  cover_arc(6, 7);
        $display("------------------------------------------------------");
        $display("Varian penyimpanan PIN    : %0s", USE_SHA256 ? "hash SHA-256" : "PIN langsung");
        $display("Coverage state FSM utama  : %0d / 8", st_hit);
        $display("Coverage transisi FSM     : %0d / 15", arc_hit);
        $display("Coverage state FSM scanner: %0d / 4", sc_hit);
        check(st_hit == 8 && arc_hit == 15 && sc_hit == 4, "coverage FSM belum 100%", -2);

        $display("Vektor diuji: %0d, pemeriksaan lulus: %0d, gagal: %0d",
                 n, pass_cnt, fail_cnt);
        if (fail_cnt == 0) $display("HASIL: PASS");
        else               $display("HASIL: FAIL");
        $display("------------------------------------------------------");
        $finish;
    end

endmodule
