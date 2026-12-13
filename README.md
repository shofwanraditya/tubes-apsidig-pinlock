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
| `sha256_core` (PIN disimpan sebagai hash, 2 clock per ronde, 129 siklus) | selesai, 44 vektor / 221 pemeriksaan PASS |
| Verilator lint `-Wall` (varian SHA dan tanpa SHA) | bersih |
| Testbench vs golden model (574 vektor, 3357 pemeriksaan), kedua varian | PASS |
| Coverage FSM: 8/8 state, 15/15 transisi, scanner 4/4 | 100% |
| Quartus DE1-SoC (Cyclone V), 50 MHz | 1072 ALM (3%), 1680 register, 0 M10K/DSP/PLL, Fmax 121,09 MHz |
| LibreLane Sky130A, 40 MHz, varian SHA-256 | DRC 0, LVS clean, setup WS +8,66 ns (ss), TNS 0, hold +0,097 ns; 13228 sel, die 488 x 499 um, 5,55 mW |
| LibreLane Sky130A, 40 MHz, varian tanpa SHA | DRC 0, LVS clean, setup WS +11,65 ns; 977 sel, die 180 x 180 um, 0,39 mW |
| Perbandingan FPGA vs ASIC | `docs/perbandingan_fpga_asic.md` |
