// ============================================================================
// pin_lock_datapath.sv
// Datapath sistem kunci PIN:
//   - buffer input PIN (geser kiri, 4 bit BCD per digit)
//   - penyimpan PIN, dua varian dipilih dengan parameter USE_SHA256:
//       USE_SHA256 = 1 : PIN disimpan sebagai hash SHA-256(SALT || PIN ASCII)
//                        256 bit; yang dibandingkan adalah hash-nya
//       USE_SHA256 = 0 : PIN disimpan apa adanya (BCD), dibandingkan langsung
//   - komparator PIN / hash
//   - penghitung percobaan salah
//   - timer milidetik dengan pemilih batas waktu
// Semua register memakai flip-flop biasa (tanpa SRAM/IP vendor).
// ============================================================================
module pin_lock_datapath
#(
    parameter int unsigned        PIN_LEN     = 4,        // jumlah digit PIN
    parameter logic [PIN_LEN*4-1:0] DEFAULT_PIN = 16'h1234, // PIN awal (BCD)
    parameter int unsigned        MAX_TRIES   = 3,        // batas salah
    parameter int unsigned        ENTRY_TO_MS = 10_000,   // batas idle input
    parameter int unsigned        UNLOCK_MS   = 5_000,    // lama terbuka
    parameter int unsigned        ERR_MS      = 1_500,    // lama tampil error
    parameter int unsigned        LOCK_MS     = 30_000,   // lama lockout
    parameter bit                 USE_SHA256  = 1'b1,     // 1 = simpan hash PIN
    parameter logic [63:0]        SALT        = 64'h4150534953444947,   // "APSISDIG"
    // SHA-256(SALT || "1234"), dihitung dengan tb/golden/sha256_vectors.py
    parameter logic [255:0]       DEFAULT_HASH =
        256'h17bc35396361533db0ae24cdd8621cdc2d3ca13f3d0382d575f157b3663dcd1a
) (
    input  logic                 clk,
    input  logic                 rst_n,
    input  logic                 tick_ms,     // enable 1 ms
    input  logic [3:0]           key_code,    // digit yang akan digeser masuk
    // Kendali dari FSM
    input  logic                 clr_entry,
    input  logic                 push_digit,
    input  logic                 save_pin,
    input  logic                 inc_tries,
    input  logic                 clr_tries,
    input  logic                 tmr_clr,
    input  logic [1:0]           tmr_sel,     // 0=ENTRY 1=UNLOCK 2=ERR 3=LOCK
    input  logic                 hash_start,  // mulai hash isi buffer
    // Status ke FSM
    output logic                 hash_done,   // hash buffer selesai
    output logic                 pin_match,
    output logic                 entry_full,
    output logic                 tries_last,
    output logic                 tmr_done,
    // Status ke luar core
    output logic [2:0]           entry_cnt,   // jumlah digit yang sudah masuk
    output logic [1:0]           tries        // jumlah percobaan salah
);

    // Kode pemilih batas waktu (harus sama dengan pin_lock_ctrl)
    localparam logic [1:0] T_UNLOCK = 2'd1;
    localparam logic [1:0] T_ERR    = 2'd2;
    localparam logic [1:0] T_LOCK   = 2'd3;

    localparam int unsigned W     = PIN_LEN * 4;
    localparam int unsigned CNT_W = 3;
    // Lebar timer cukup untuk batas waktu terbesar
    localparam int unsigned TMAX  = (LOCK_MS > ENTRY_TO_MS) ?
                                    ((LOCK_MS > UNLOCK_MS) ? LOCK_MS : UNLOCK_MS) :
                                    ((ENTRY_TO_MS > UNLOCK_MS) ? ENTRY_TO_MS : UNLOCK_MS);
    localparam int unsigned TMR_W = $clog2(TMAX + 1);

    logic [W-1:0]      entry_q;     // buffer input
    logic [CNT_W-1:0]  cnt_q;       // jumlah digit di buffer
    logic [1:0]        tries_q;     // percobaan salah
    logic [TMR_W-1:0]  tmr_q;       // timer ms

    // ------------------------------------------------------------------
    // Buffer input: clr_entry didahulukan, lalu digit baru digeser masuk
    // ------------------------------------------------------------------
    logic [W-1:0]     entry_base;
    logic [CNT_W-1:0] cnt_base;
    assign entry_base = clr_entry ? '0 : entry_q;
    assign cnt_base   = clr_entry ? '0 : cnt_q;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            entry_q <= '0;
            cnt_q   <= '0;
        end else if (push_digit && (cnt_base < CNT_W'(PIN_LEN))) begin
            entry_q <= {entry_base[W-5:0], key_code};
            cnt_q   <= cnt_base + 1'b1;
        end else begin
            entry_q <= entry_base;
            cnt_q   <= cnt_base;
        end
    end

    // ------------------------------------------------------------------
    // Penyimpan dan pembanding PIN
    // ------------------------------------------------------------------
    logic key_match;    // isi buffer cocok dengan yang tersimpan

    generate
        if (USE_SHA256) begin : g_sha
            // Susun satu blok pesan SHA-256: SALT, digit PIN dalam ASCII,
            // bit '1' penutup, nol, lalu panjang pesan 64 bit (padding FIPS)
            localparam int unsigned MSG_BITS = 64 + 8 * PIN_LEN;
            logic [511:0] block;
            always_comb begin
                block = '0;
                block[511 -: 64] = SALT;
                for (int i = 0; i < PIN_LEN; i++)
                    block[447 - 8*i -: 8] = {4'h3, entry_q[W - 1 - 4*i -: 4]};
                block[511 - MSG_BITS] = 1'b1;
                block[63:0] = 64'(MSG_BITS);
            end

            logic         sha_busy;
            logic [255:0] digest;
            logic [255:0] hash_q;     // hash PIN tersimpan

            sha256_core u_sha (
                .clk    (clk),
                .rst_n  (rst_n),
                .start  (hash_start),
                .block  (block),
                .busy   (sha_busy),
                .done   (hash_done),
                .digest (digest)
            );

            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n)        hash_q <= DEFAULT_HASH;
                else if (save_pin) hash_q <= digest;
            end

            assign key_match = (digest == hash_q);

            logic unused_sha;
            assign unused_sha = ^{sha_busy, DEFAULT_PIN};
        end else begin : g_plain
            // Tanpa hash: PIN BCD disimpan langsung, "hash" selesai 1 siklus
            logic [W-1:0] pin_q;
            logic         done_q;

            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    pin_q  <= DEFAULT_PIN;
                    done_q <= 1'b0;
                end else begin
                    done_q <= hash_start;
                    if (save_pin) pin_q <= entry_q;
                end
            end

            assign hash_done = done_q;
            assign key_match = (entry_q == pin_q);

            logic unused_plain;
            assign unused_plain = ^{SALT, DEFAULT_HASH};
        end
    endgenerate

    // ------------------------------------------------------------------
    // Penghitung percobaan salah
    // ------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)          tries_q <= '0;
        else if (clr_tries)  tries_q <= '0;
        else if (inc_tries)  tries_q <= tries_q + 1'b1;
    end

    // ------------------------------------------------------------------
    // Timer milidetik (jenuh di nilai maksimum)
    // ------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)                                tmr_q <= '0;
        else if (tmr_clr)                          tmr_q <= '0;
        else if (tick_ms && (tmr_q != '1))         tmr_q <= tmr_q + 1'b1;
    end

    // Pemilih batas waktu (multiplexer konstanta) dan komparator
    logic [TMR_W-1:0] tmr_limit;
    always_comb begin
        case (tmr_sel)
            T_UNLOCK: tmr_limit = TMR_W'(UNLOCK_MS);
            T_ERR:    tmr_limit = TMR_W'(ERR_MS);
            T_LOCK:   tmr_limit = TMR_W'(LOCK_MS);
            default:  tmr_limit = TMR_W'(ENTRY_TO_MS);
        endcase
    end

    assign tmr_done   = (tmr_q >= tmr_limit);
    assign entry_full = (cnt_q == CNT_W'(PIN_LEN));
    assign pin_match  = entry_full && key_match;
    assign tries_last = (tries_q == 2'(MAX_TRIES - 1));
    assign entry_cnt  = cnt_q;
    assign tries      = tries_q;

endmodule
