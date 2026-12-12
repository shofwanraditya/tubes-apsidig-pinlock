// ============================================================================
// pin_lock_core.sv
// Top-level core PORTABLE sistem keamanan kunci PIN berbasis keypad 4x4.
// Tidak berisi PLL, pemetaan pin, maupun primitive vendor sehingga RTL yang
// sama dipakai untuk prototipe FPGA (lewat wrapper) dan alur ASIC LibreLane.
//
// Hierarki:
//   pin_lock_core
//     +-- tick_gen           (enable 1 ms)
//     +-- keypad_scanner     (scan baris, debounce, decode tombol)
//     +-- pin_lock_ctrl      (control path: FSM utama)
//     +-- pin_lock_datapath  (datapath: buffer, PIN, komparator, timer)
//           +-- sha256_core  (hash PIN, bila USE_SHA256 = 1)
// ============================================================================
module pin_lock_core
#(
    parameter int unsigned          CLK_FREQ_HZ = 50_000_000, // clock sistem
    parameter int unsigned          PIN_LEN     = 4,          // digit PIN (<=7)
    parameter logic [PIN_LEN*4-1:0] DEFAULT_PIN = 16'h1234,   // PIN awal (BCD)
    parameter int unsigned          MAX_TRIES   = 3,          // salah sebelum lockout (<=3)
    parameter int unsigned          DEB_MS      = 20,         // debounce keypad
    parameter int unsigned          ENTRY_TO_MS = 10_000,     // batas idle input
    parameter int unsigned          UNLOCK_MS   = 5_000,      // lama terbuka
    parameter int unsigned          ERR_MS      = 1_500,      // lama tampil error
    parameter int unsigned          LOCK_MS     = 30_000,     // lama lockout
    parameter bit                   USE_SHA256  = 1'b1,       // 1 = PIN disimpan sebagai hash
    parameter logic [63:0]          SALT        = 64'h4150534953444947, // "APSISDIG"
    // SHA-256(SALT || "1234"); hitung ulang bila DEFAULT_PIN/SALT diubah:
    //   python3 tb/golden/sha256_vectors.py --pin 1234 --salt APSISDIG
    parameter logic [255:0]         DEFAULT_HASH =
        256'h17bc35396361533db0ae24cdd8621cdc2d3ca13f3d0382d575f157b3663dcd1a
) (
    input  logic       clk,         // clock sistem
    input  logic       rst_n,       // reset asinkron aktif rendah
    // Antarmuka keypad 4x4
    output logic [3:0] kp_row_n,    // baris, aktif rendah
    input  logic [3:0] kp_col_n,    // kolom, aktif rendah (butuh pull-up)
    // Keluaran aktuator dan status
    output logic       unlock,      // 1 = solenoid/relay pintu dibuka
    output logic       alarm,       // 1 = lockout (buzzer/alarm)
    output logic       error,       // 1 = PIN salah
    output logic [2:0] state,       // kode state FSM (untuk tampilan)
    output logic [2:0] entry_cnt,   // jumlah digit yang sudah diketik
    output logic [1:0] tries,       // jumlah percobaan salah
    output logic       key_valid,   // pulsa tombol diterima
    output logic [3:0] key_code     // kode tombol terakhir
);

    // Kode state FSM (sama dengan enum state_t di pin_lock_ctrl)
    localparam logic [2:0] S_UNLOCKED = 3'd3;
    localparam logic [2:0] S_WRONG    = 3'd4;
    localparam logic [2:0] S_LOCKOUT  = 3'd5;

    logic     tick_ms;
    logic     pin_match, entry_full, tries_last, tmr_done;
    logic     clr_entry, push_digit, save_pin, inc_tries, clr_tries, tmr_clr;
    logic     hash_start, hash_done;
    logic [1:0] tmr_sel;
    logic [2:0] state_e;

    tick_gen #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .TICK_HZ     (1_000)
    ) u_tick (
        .clk   (clk),
        .rst_n (rst_n),
        .tick  (tick_ms)
    );

    keypad_scanner #(
        .DEB_MS (DEB_MS)
    ) u_scan (
        .clk       (clk),
        .rst_n     (rst_n),
        .tick_ms   (tick_ms),
        .kp_col_n  (kp_col_n),
        .kp_row_n  (kp_row_n),
        .key_valid (key_valid),
        .key_code  (key_code)
    );

    pin_lock_ctrl u_ctrl (
        .clk        (clk),
        .rst_n      (rst_n),
        .key_valid  (key_valid),
        .key_code   (key_code),
        .pin_match  (pin_match),
        .entry_full (entry_full),
        .tries_last (tries_last),
        .tmr_done   (tmr_done),
        .hash_done  (hash_done),
        .hash_start (hash_start),
        .clr_entry  (clr_entry),
        .push_digit (push_digit),
        .save_pin   (save_pin),
        .inc_tries  (inc_tries),
        .clr_tries  (clr_tries),
        .tmr_clr    (tmr_clr),
        .tmr_sel    (tmr_sel),
        .state      (state_e)
    );

    pin_lock_datapath #(
        .PIN_LEN     (PIN_LEN),
        .DEFAULT_PIN (DEFAULT_PIN),
        .MAX_TRIES   (MAX_TRIES),
        .ENTRY_TO_MS (ENTRY_TO_MS),
        .UNLOCK_MS   (UNLOCK_MS),
        .ERR_MS      (ERR_MS),
        .LOCK_MS     (LOCK_MS),
        .USE_SHA256  (USE_SHA256),
        .SALT        (SALT),
        .DEFAULT_HASH(DEFAULT_HASH)
    ) u_dp (
        .clk        (clk),
        .rst_n      (rst_n),
        .tick_ms    (tick_ms),
        .key_code   (key_code),
        .clr_entry  (clr_entry),
        .push_digit (push_digit),
        .save_pin   (save_pin),
        .inc_tries  (inc_tries),
        .clr_tries  (clr_tries),
        .tmr_clr    (tmr_clr),
        .tmr_sel    (tmr_sel),
        .hash_start (hash_start),
        .hash_done  (hash_done),
        .pin_match  (pin_match),
        .entry_full (entry_full),
        .tries_last (tries_last),
        .tmr_done   (tmr_done),
        .entry_cnt  (entry_cnt),
        .tries      (tries)
    );

    // Keluaran aktuator didekode langsung dari state (Moore)
    assign unlock = (state_e == S_UNLOCKED);
    assign alarm  = (state_e == S_LOCKOUT);
    assign error  = (state_e == S_WRONG);
    assign state  = state_e;

endmodule
