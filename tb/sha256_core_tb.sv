// ============================================================================
// sha256_core_tb.sv
// Testbench self-checking untuk sha256_core.
// Vektor dari tb/golden/sha256_vectors.py (hashlib): pesan kosong, "abc"
// (contoh FIPS 180-4), pesan 55 byte, dan pesan acak. Diperiksa: digest,
// lama perhitungan (129 siklus busy), pulsa done, dan start saat busy.
// ============================================================================
`timescale 1ns/1ps

module sha256_core_tb;

    logic         clk = 1'b0;
    logic         rst_n = 1'b0;
    logic         start = 1'b0;
    logic [511:0] block = '0;
    logic         busy, done;
    logic [255:0] digest;

    always #10 clk = ~clk;   // 50 MHz

    sha256_core dut (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (start),
        .block  (block),
        .busy   (busy),
        .done   (done),
        .digest (digest)
    );

    int fd, n, rc, cycles, pass_cnt = 0, fail_cnt = 0;
    logic [511:0] v_block;
    logic [255:0] v_digest;
    reg [8*256-1:0] vec_file;

    task automatic check(input bit cond, input string what);
        if (cond) pass_cnt++;
        else begin
            fail_cnt++;
            $display("FAIL: %0s (t=%0t)", what, $time);
        end
    endtask

    initial begin
        $dumpfile("sha256_core_tb.vcd");
        $dumpvars(0, sha256_core_tb);

        if (!$value$plusargs("VEC=%s", vec_file))
            vec_file = "../tb/vectors/sha256_vectors.txt";
        fd = $fopen(vec_file, "r");
        if (fd == 0) begin
            $display("FAIL: berkas vektor tidak ditemukan: %0s", vec_file);
            $finish;
        end
        rc = $fscanf(fd, "%d\n", n);

        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        @(posedge clk);
        check(!busy && !done, "kondisi setelah reset");

        for (int i = 0; i < n; i++) begin
            rc = $fscanf(fd, "%h %h\n", v_block, v_digest);
            @(negedge clk);
            block = v_block;
            start = 1'b1;
            @(negedge clk);
            start = 1'b0;
            block = ~v_block;          // blok diubah: core harus sudah menyimpannya
            check(busy, "busy tidak naik setelah start");
            cycles = 0;
            while (!done && cycles <= 200) begin
                @(negedge clk);
                cycles++;
                if (i == 1 && cycles == 10) begin
                    start = 1'b1;      // start saat busy harus diabaikan
                    @(negedge clk);
                    start = 1'b0;
                    cycles++;
                end
            end
            check(cycles == 129, $sformatf("vektor %0d: lama %0d siklus, harus 129", i, cycles));
            check(digest == v_digest, $sformatf("vektor %0d: digest %h, harus %h", i, digest, v_digest));
            @(negedge clk);
            check(!done && !busy, $sformatf("vektor %0d: done harus pulsa 1 siklus", i));
            check(digest == v_digest, $sformatf("vektor %0d: digest tidak stabil", i));
        end
        $fclose(fd);

        $display("------------------------------------------------------");
        $display("Vektor SHA-256: %0d, lulus: %0d, gagal: %0d", n, pass_cnt, fail_cnt);
        if (fail_cnt == 0) $display("HASIL: PASS");
        else               $display("HASIL: FAIL");
        $display("------------------------------------------------------");
        $finish;
    end

endmodule
