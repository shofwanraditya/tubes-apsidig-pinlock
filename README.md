# Portable Core Sistem Keamanan Kunci PIN Berbasis Keypad

Tugas Besar ACK3DAB3 Aplikasi Sistem Digital.
Judul: *Desain Arsitektur Portable Core Sistem Keamanan Kunci PIN Berbasis Keypad dengan Implementasi Prototipe FPGA dan Sintesis ASIC Open-PDK*.

Satu core SystemVerilog (`src/`) yang sama dipakai untuk prototipe FPGA DE1-SoC (`fpga/`) dan alur RTL-to-GDSII LibreLane (`librelane/`).

## Struktur repo

| Folder | Isi |
|---|---|
| `src/` | RTL core portable: `pin_lock_core`, submodulnya, dan `sha256_core` |
| `tb/` | Testbench self-checking, golden model Python, test vector |
| `sim/` | Skrip simulasi (Icarus, QuestaSim) dan lint Verilator |
| `fpga/de1soc/` | Wrapper DE1-SoC, `.qsf` (pin), `.sdc` (timing), `.qpf` |
| `librelane/` | `config.json` (dengan SHA-256) dan `config_tanpa_sha.json` (pembanding) |
| `docs/` | Spesifikasi, panduan FPGA, panduan LibreLane, laporan, slide |

## Cara menjalankan

Simulasi (dari folder `sim/`):

```sh
sh lint.sh            # Verilator lint, harus bersih
sh run_iverilog.sh    # golden model -> vektor -> simulasi -> PASS/FAIL
```

Di QuestaSim: dari folder `tb/golden` jalankan dulu `python sha256_vectors.py` dan `python pin_lock_model.py`, lalu di console Questa `cd <repo>/sim`, kemudian `do run_sha256.do` (uji SHA-256) dan `do run_tb.do` (uji core penuh).

FPGA: buka `fpga/de1soc/pin_lock.qpf` di Quartus, Compile, lalu Program. Lihat `docs/panduan_fpga_de1soc.md`.

ASIC: lihat `docs/panduan_librelane.md`.

Hasil: `docs/hasil_fpga.md` (Quartus), `docs/hasil_librelane.md` (LibreLane run 1-7, dengan vs tanpa SHA), `docs/perbandingan_fpga_asic.md` (tabel FPGA vs ASIC).

## Status

| Item | Status |
|---|---|
| RTL core (8 state FSM utama + 4 state FSM scanner) | selesai |
| `sha256_core` (PIN disimpan sebagai hash) | selesai, 44 vektor PASS |
| Verilator lint `-Wall` (varian SHA dan tanpa SHA) | bersih |
| Testbench vs golden model (574 vektor, 3357 pemeriksaan), kedua varian | PASS |
| Coverage FSM: 8/8 state, 15/15 transisi, scanner 4/4 | 100% |
| Sintesis Yosys generik: tanpa latch | OK (SHA: 6858 sel / 1115 FF, tanpa SHA: 675 sel / 100 FF) |
| Wrapper DE1-SoC + constraint | siap dikompilasi di Quartus |
| LibreLane Sky130 | config siap, belum dijalankan |
