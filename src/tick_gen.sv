// ============================================================================
// tick_gen.sv
// Pembangkit pulsa tick periodik (default 1 kHz = 1 ms) dari clock sistem.
// Dipakai sebagai "enable" untuk semua penghitung waktu di dalam core,
// sehingga core tidak memerlukan PLL atau clock turunan (tetap portable).
// ============================================================================
module tick_gen #(
    parameter int unsigned CLK_FREQ_HZ = 50_000_000, // frekuensi clock sistem
    parameter int unsigned TICK_HZ     = 1_000       // frekuensi tick keluaran
) (
    input  logic clk,     // clock sistem
    input  logic rst_n,   // reset asinkron aktif rendah
    output logic tick     // pulsa 1 siklus clock setiap 1/TICK_HZ detik
);

    // Jumlah siklus clock per tick (minimal 1 agar tetap valid di simulasi)
    localparam int unsigned DIV   = (CLK_FREQ_HZ / TICK_HZ) < 1 ? 1 : (CLK_FREQ_HZ / TICK_HZ);
    localparam int unsigned CNT_W = (DIV > 1) ? $clog2(DIV) : 1;

    logic [CNT_W-1:0] cnt_q;   // penghitung siklus

    // Penghitung naik 0..DIV-1, lalu kembali ke 0 sambil menghasilkan tick
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt_q <= '0;
            tick  <= 1'b0;
        end else if (cnt_q == CNT_W'(DIV - 1)) begin
            cnt_q <= '0;
            tick  <= 1'b1;
        end else begin
            cnt_q <= cnt_q + 1'b1;
            tick  <= 1'b0;
        end
    end

endmodule
