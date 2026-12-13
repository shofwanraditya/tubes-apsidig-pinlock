// ============================================================================
// pin_lock_ctrl.sv
// Control path: FSM Moore/Mealy utama sistem kunci PIN.
// FSM hanya mengeluarkan sinyal kendali; seluruh penyimpanan data
// (PIN, buffer input, penghitung salah, timer) berada di pin_lock_datapath.
// ============================================================================
module pin_lock_ctrl
(
    input  logic       clk,
    input  logic       rst_n,
    // Masukan dari scanner keypad
    input  logic       key_valid,   // pulsa tombol sah
    input  logic [3:0] key_code,    // kode tombol
    // Status dari datapath
    input  logic       pin_match,   // buffer == PIN tersimpan dan penuh
    input  logic       entry_full,  // buffer sudah berisi PIN_LEN digit
    input  logic       tries_last,  // percobaan salah ini adalah yang terakhir
    input  logic       tmr_done,    // timer telah mencapai batas terpilih
    input  logic       hash_done,   // hash isi buffer selesai
    // Sinyal kendali ke datapath
    output logic       clr_entry,   // kosongkan buffer input
    output logic       push_digit,  // geser digit baru ke buffer
    output logic       save_pin,    // salin buffer ke register PIN
    output logic       inc_tries,   // tambah penghitung salah
    output logic       clr_tries,   // nolkan penghitung salah
    output logic       tmr_clr,     // nolkan timer
    output logic       hash_start,  // mulai hash isi buffer
    output logic [1:0] tmr_sel,     // pilih batas waktu timer (0..3)
    // Status
    output logic [2:0] state        // kode state saat ini
);

    // Kode tombol non-digit dari keypad_scanner
    localparam logic [3:0] KEY_A    = 4'd10;  // masuk mode ganti PIN
    localparam logic [3:0] KEY_D    = 4'd13;  // kunci kembali segera
    localparam logic [3:0] KEY_STAR = 4'd14;  // hapus / batal
    localparam logic [3:0] KEY_HASH = 4'd15;  // enter / konfirmasi

    // State FSM pengendali utama (enum, 7 state)
    typedef enum logic [2:0] {
        S_IDLE     = 3'd0,  // terkunci, menunggu digit pertama
        S_ENTRY    = 3'd1,  // memasukkan PIN
        S_CHECK    = 3'd2,  // membandingkan PIN (1 siklus)
        S_UNLOCKED = 3'd3,  // terbuka, relock otomatis setelah UNLOCK_MS
        S_WRONG    = 3'd4,  // PIN salah, tampil error selama ERR_MS
        S_LOCKOUT  = 3'd5,  // terlalu banyak salah, blokir LOCK_MS
        S_SET_PIN  = 3'd6,  // memasukkan PIN baru
        S_HASH     = 3'd7   // menunggu hash buffer (SHA-256: 129 siklus)
    } state_t;

    // Pemilih batas waktu timer (harus sama dengan pin_lock_datapath)
    localparam logic [1:0] T_ENTRY  = 2'd0;   // idle input ENTRY / SET_PIN
    localparam logic [1:0] T_UNLOCK = 2'd1;   // lama terbuka
    localparam logic [1:0] T_ERR    = 2'd2;   // lama tampil error
    localparam logic [1:0] T_LOCK   = 2'd3;   // lama lockout

    state_t state_q, state_d;
    logic   set_mode_q, set_mode_d;   // 1 = hash untuk PIN baru, 0 = verifikasi

    logic is_digit;
    assign is_digit = key_valid && (key_code <= 4'd9);

    // ------------------------------------------------------------------
    // Logika next-state dan keluaran kendali (kombinasional)
    // ------------------------------------------------------------------
    always_comb begin
        state_d    = state_q;
        clr_entry  = 1'b0;
        push_digit = 1'b0;
        save_pin   = 1'b0;
        inc_tries  = 1'b0;
        clr_tries  = 1'b0;
        hash_start = 1'b0;
        set_mode_d = set_mode_q;

        case (state_q)
            S_IDLE: begin
                // Digit pertama memulai pengisian PIN
                if (is_digit) begin
                    state_d    = S_ENTRY;
                    clr_entry  = 1'b1;
                    push_digit = 1'b1;
                end
            end

            S_ENTRY: begin
                if (is_digit) begin
                    push_digit = 1'b1;          // digit lebih diabaikan datapath
                end else if (key_valid && key_code == KEY_STAR) begin
                    state_d   = S_IDLE;         // batal
                    clr_entry = 1'b1;
                end else if (key_valid && key_code == KEY_HASH) begin
                    state_d    = S_HASH;        // enter: hash dulu lalu cek
                    hash_start = 1'b1;
                    set_mode_d = 1'b0;
                end else if (tmr_done) begin
                    state_d   = S_IDLE;         // tidak ada input terlalu lama
                    clr_entry = 1'b1;
                end
            end

            S_CHECK: begin
                clr_entry = 1'b1;
                if (pin_match) begin
                    state_d   = S_UNLOCKED;
                    clr_tries = 1'b1;
                end else if (tries_last) begin
                    state_d   = S_LOCKOUT;
                    inc_tries = 1'b1;
                end else begin
                    state_d   = S_WRONG;
                    inc_tries = 1'b1;
                end
            end

            S_WRONG: begin
                if (tmr_done) state_d = S_IDLE;
            end

            S_LOCKOUT: begin
                // Semua tombol diabaikan selama lockout
                if (tmr_done) begin
                    state_d   = S_IDLE;
                    clr_tries = 1'b1;
                end
            end

            S_UNLOCKED: begin
                if (key_valid && (key_code == KEY_D || key_code == KEY_STAR)) begin
                    state_d = S_IDLE;           // kunci kembali manual
                end else if (key_valid && key_code == KEY_A) begin
                    state_d   = S_SET_PIN;      // mode ganti PIN
                    clr_entry = 1'b1;
                end else if (tmr_done) begin
                    state_d = S_IDLE;           // relock otomatis
                end
            end

            S_SET_PIN: begin
                if (is_digit) begin
                    push_digit = 1'b1;
                end else if (key_valid && key_code == KEY_HASH && entry_full) begin
                    state_d    = S_HASH;        // hash PIN baru lalu simpan
                    hash_start = 1'b1;
                    set_mode_d = 1'b1;
                end else if (key_valid && key_code == KEY_STAR) begin
                    state_d   = S_UNLOCKED;     // batal, kembali terbuka
                    clr_entry = 1'b1;
                end else if (tmr_done) begin
                    state_d   = S_IDLE;         // batas waktu, PIN tidak diubah
                    clr_entry = 1'b1;
                end
            end

            S_HASH: begin
                if (hash_done) begin
                    if (set_mode_q) begin
                        state_d   = S_IDLE;     // simpan hash PIN baru, kunci
                        save_pin  = 1'b1;
                        clr_entry = 1'b1;
                    end else begin
                        state_d   = S_CHECK;    // bandingkan hash
                    end
                end
            end

            default: begin
                state_d   = S_IDLE;
                clr_entry = 1'b1;
            end
        endcase

        // Timer dinolkan setiap pindah state atau ada digit baru
        tmr_clr = (state_d != state_q) || push_digit;
    end

    // Batas waktu yang dipakai bergantung pada state saat ini
    always_comb begin
        case (state_q)
            S_UNLOCKED: tmr_sel = T_UNLOCK;
            S_WRONG:    tmr_sel = T_ERR;
            S_LOCKOUT:  tmr_sel = T_LOCK;
            default:    tmr_sel = T_ENTRY;
        endcase
    end

    // ------------------------------------------------------------------
    // Register state
    // ------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_q    <= S_IDLE;
            set_mode_q <= 1'b0;
        end else begin
            state_q    <= state_d;
            set_mode_q <= set_mode_d;
        end
    end

    assign state = state_q;

endmodule
