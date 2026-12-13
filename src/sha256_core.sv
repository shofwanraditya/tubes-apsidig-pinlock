// ============================================================================
// sha256_core.sv
// Inti hash SHA-256 (FIPS 180-4) untuk SATU blok pesan 512 bit.
//
// Arsitektur iteratif: satu ronde kompresi per DUA siklus clock, 64 ronde.
//   - start (1 siklus) memuat blok, menginisialisasi a..h dengan H0
//   - busy = 1 selama 64 x 2 siklus ronde + 1 siklus finalisasi (129 siklus)
//   - done = pulsa 1 siklus setelah finalisasi; digest valid sejak done
//     dan tetap stabil (disimpan di register) sampai hash berikutnya selesai
// Optimasi timing (untuk menutup timing ASIC di corner ss Sky130):
//   - Fase 0 (phase_q = 0): T1, T2 dan W[t+16] dihitung lalu disimpan di
//     register t1_q, t2_q, wn_q.
//   - Fase 1 (phase_q = 1): a = T1 + T2, e = d + T1, geser register kerja
//     dan jendela W. Jalur kombinasional terpanjang turun dari sekitar
//     5 operand berurutan menjadi 3 operand.
//   - h + K[t] + W[t] dihitung satu ronde lebih awal (register hkw_q),
//     dan K[t+1] diambil dari tabel satu ronde lebih awal (register k_q).
//   - Digest akhir (a..h + H0) dihitung di siklus finalisasi dan disimpan
//     di register digest, sehingga penjumlah digest tidak berada di jalur
//     yang sama dengan pembanding PIN di datapath.
// Latensi 129 siklus = 2,6 us pada 50 MHz, tidak terasa bagi pengguna keypad.
// Message schedule W disimpan sebagai jendela geser 16 kata (512 bit),
// sehingga tidak perlu memori 64 kata. Konstanta K berupa tabel logika
// (bukan SRAM/ROM vendor), jadi modul tetap portable untuk FPGA dan ASIC.
// Pesan yang lebih dari satu blok tidak didukung (tidak diperlukan untuk
// PIN: salt 8 byte + PIN beberapa byte selalu muat dalam satu blok).
// ============================================================================
module sha256_core (
    input  logic         clk,     // clock sistem
    input  logic         rst_n,   // reset asinkron aktif rendah
    input  logic         start,   // mulai hash (diabaikan saat busy)
    input  logic [511:0] block,   // blok pesan yang sudah di-padding
    output logic         busy,    // 1 = sedang menghitung
    output logic         done,    // pulsa 1 siklus saat hasil siap
    output logic [255:0] digest   // hasil hash H0..H7 (big-endian)
);

    // Nilai awal hash H0..H7
    localparam logic [255:0] H_INIT = {
        32'h6a09e667, 32'hbb67ae85, 32'h3c6ef372, 32'ha54ff53a,
        32'h510e527f, 32'h9b05688c, 32'h1f83d9ab, 32'h5be0cd19
    };

    // ------------------------------------------------------------------
    // Fungsi logika SHA-256
    // ------------------------------------------------------------------
    function automatic logic [31:0] rotr(input logic [31:0] x, input int n);
        rotr = (x >> n) | (x << (32 - n));
    endfunction

    function automatic logic [31:0] big_sigma0(input logic [31:0] x);
        big_sigma0 = rotr(x, 2) ^ rotr(x, 13) ^ rotr(x, 22);
    endfunction

    function automatic logic [31:0] big_sigma1(input logic [31:0] x);
        big_sigma1 = rotr(x, 6) ^ rotr(x, 11) ^ rotr(x, 25);
    endfunction

    function automatic logic [31:0] small_sigma0(input logic [31:0] x);
        small_sigma0 = rotr(x, 7) ^ rotr(x, 18) ^ (x >> 3);
    endfunction

    function automatic logic [31:0] small_sigma1(input logic [31:0] x);
        small_sigma1 = rotr(x, 17) ^ rotr(x, 19) ^ (x >> 10);
    endfunction

    // Konstanta ronde K[t] (akar pangkat tiga 64 bilangan prima pertama)
    function automatic logic [31:0] k_const(input logic [5:0] t);
        case (t)
            6'd0 : k_const = 32'h428a2f98;
            6'd1 : k_const = 32'h71374491;
            6'd2 : k_const = 32'hb5c0fbcf;
            6'd3 : k_const = 32'he9b5dba5;
            6'd4 : k_const = 32'h3956c25b;
            6'd5 : k_const = 32'h59f111f1;
            6'd6 : k_const = 32'h923f82a4;
            6'd7 : k_const = 32'hab1c5ed5;
            6'd8 : k_const = 32'hd807aa98;
            6'd9 : k_const = 32'h12835b01;
            6'd10: k_const = 32'h243185be;
            6'd11: k_const = 32'h550c7dc3;
            6'd12: k_const = 32'h72be5d74;
            6'd13: k_const = 32'h80deb1fe;
            6'd14: k_const = 32'h9bdc06a7;
            6'd15: k_const = 32'hc19bf174;
            6'd16: k_const = 32'he49b69c1;
            6'd17: k_const = 32'hefbe4786;
            6'd18: k_const = 32'h0fc19dc6;
            6'd19: k_const = 32'h240ca1cc;
            6'd20: k_const = 32'h2de92c6f;
            6'd21: k_const = 32'h4a7484aa;
            6'd22: k_const = 32'h5cb0a9dc;
            6'd23: k_const = 32'h76f988da;
            6'd24: k_const = 32'h983e5152;
            6'd25: k_const = 32'ha831c66d;
            6'd26: k_const = 32'hb00327c8;
            6'd27: k_const = 32'hbf597fc7;
            6'd28: k_const = 32'hc6e00bf3;
            6'd29: k_const = 32'hd5a79147;
            6'd30: k_const = 32'h06ca6351;
            6'd31: k_const = 32'h14292967;
            6'd32: k_const = 32'h27b70a85;
            6'd33: k_const = 32'h2e1b2138;
            6'd34: k_const = 32'h4d2c6dfc;
            6'd35: k_const = 32'h53380d13;
            6'd36: k_const = 32'h650a7354;
            6'd37: k_const = 32'h766a0abb;
            6'd38: k_const = 32'h81c2c92e;
            6'd39: k_const = 32'h92722c85;
            6'd40: k_const = 32'ha2bfe8a1;
            6'd41: k_const = 32'ha81a664b;
            6'd42: k_const = 32'hc24b8b70;
            6'd43: k_const = 32'hc76c51a3;
            6'd44: k_const = 32'hd192e819;
            6'd45: k_const = 32'hd6990624;
            6'd46: k_const = 32'hf40e3585;
            6'd47: k_const = 32'h106aa070;
            6'd48: k_const = 32'h19a4c116;
            6'd49: k_const = 32'h1e376c08;
            6'd50: k_const = 32'h2748774c;
            6'd51: k_const = 32'h34b0bcb5;
            6'd52: k_const = 32'h391c0cb3;
            6'd53: k_const = 32'h4ed8aa4a;
            6'd54: k_const = 32'h5b9cca4f;
            6'd55: k_const = 32'h682e6ff3;
            6'd56: k_const = 32'h748f82ee;
            6'd57: k_const = 32'h78a5636f;
            6'd58: k_const = 32'h84c87814;
            6'd59: k_const = 32'h8cc70208;
            6'd60: k_const = 32'h90befffa;
            6'd61: k_const = 32'ha4506ceb;
            6'd62: k_const = 32'hbef9a3f7;
            6'd63: k_const = 32'hc67178f2;
            default: k_const = 32'h0;
        endcase
    endfunction

    // ------------------------------------------------------------------
    // Register
    // ------------------------------------------------------------------
    logic [511:0] w_q;        // jendela W[t..t+15], W[t] di bit teratas
    logic [31:0]  a_q, b_q, c_q, d_q, e_q, f_q, g_q, h_q;
    logic [5:0]   rnd_q;      // nomor ronde 0..63
    logic         phase_q;    // 0 = hitung T1/T2, 1 = perbarui register kerja
    logic         fin_q;      // 1 = siklus finalisasi digest
    logic [31:0]  hkw_q;      // h + K[t] + W[t] untuk ronde saat ini
    logic [31:0]  k_q;        // K[t+1], disiapkan satu ronde lebih awal
    logic [31:0]  t1_q, t2_q; // T1 dan T2 hasil fase 0
    logic [31:0]  wn_q;       // W[t+16] hasil fase 0

    // Kata-kata jendela yang dipakai
    logic [31:0] w0, w1, w9, w14;
    assign w0  = w_q[511:480];
    assign w1  = w_q[479:448];
    assign w9  = w_q[223:192];
    assign w14 = w_q[63:32];

    // ------------------------------------------------------------------
    // Logika ronde (kombinasional)
    // ------------------------------------------------------------------
    logic [31:0] ch, maj, t1, t2, w_new, hkw_next, hkw_first;
    always_comb begin
        ch    = (e_q & f_q) ^ (~e_q & g_q);
        maj   = (a_q & b_q) ^ (a_q & c_q) ^ (b_q & c_q);
        // T1 = h + S1(e) + Ch(e,f,g) + K[t] + W[t]; bagian h + K + W sudah di hkw_q
        t1    = hkw_q + big_sigma1(e_q) + ch;
        t2    = big_sigma0(a_q) + maj;
        // W[t+16] = s1(W[t+14]) + W[t+9] + s0(W[t+1]) + W[t]
        w_new = small_sigma1(w14) + w9 + small_sigma0(w1) + w0;
        // Untuk ronde t+1: h(t+1) = g(t), W[t+1] = w1, K[t+1]
        hkw_next  = g_q + k_q + w1;
    end

    // Untuk ronde 0 saat start: h = H7 awal, K[0], W[0] = kata teratas blok
    assign hkw_first = H_INIT[31:0] + k_const(6'd0) + block[511:480];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            w_q     <= '0;
            {a_q, b_q, c_q, d_q, e_q, f_q, g_q, h_q} <= H_INIT;
            rnd_q   <= '0;
            phase_q <= 1'b0;
            fin_q   <= 1'b0;
            hkw_q   <= '0;
            k_q     <= '0;
            t1_q    <= '0;
            t2_q    <= '0;
            wn_q    <= '0;
            digest  <= '0;
            busy    <= 1'b0;
            done    <= 1'b0;
        end else begin
            done <= 1'b0;
            if (!busy) begin
                if (start) begin
                    // Muat blok baru dan nilai awal hash
                    w_q     <= block;
                    {a_q, b_q, c_q, d_q, e_q, f_q, g_q, h_q} <= H_INIT;
                    rnd_q   <= '0;
                    phase_q <= 1'b0;
                    fin_q   <= 1'b0;
                    hkw_q   <= hkw_first;
                    k_q     <= k_const(6'd1);
                    busy    <= 1'b1;
                end
            end else if (fin_q) begin
                // Finalisasi: digest = H0 + nilai kerja (hanya satu blok)
                digest <= {
                    a_q + H_INIT[255:224], b_q + H_INIT[223:192],
                    c_q + H_INIT[191:160], d_q + H_INIT[159:128],
                    e_q + H_INIT[127:96],  f_q + H_INIT[95:64],
                    g_q + H_INIT[63:32],   h_q + H_INIT[31:0]
                };
                fin_q <= 1'b0;
                busy  <= 1'b0;
                done  <= 1'b1;
            end else if (!phase_q) begin
                // Fase 0: simpan T1, T2 dan W[t+16]
                t1_q    <= t1;
                t2_q    <= t2;
                wn_q    <= w_new;
                phase_q <= 1'b1;
            end else begin
                // Fase 1: ronde ke-rnd_q selesai
                h_q <= g_q;
                g_q <= f_q;
                f_q <= e_q;
                e_q <= d_q + t1_q;
                d_q <= c_q;
                c_q <= b_q;
                b_q <= a_q;
                a_q <= t1_q + t2_q;
                w_q <= {w_q[479:0], wn_q};
                hkw_q   <= hkw_next;
                k_q     <= k_const(rnd_q + 6'd2);
                rnd_q   <= rnd_q + 1'b1;
                phase_q <= 1'b0;
                if (rnd_q == 6'd63) fin_q <= 1'b1;
            end
        end
    end

endmodule
