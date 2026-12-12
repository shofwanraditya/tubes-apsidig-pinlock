# Hasil Implementasi FPGA (DE1-SoC)

Quartus Prime 25.1std.0 Build 1129 SC Lite Edition, kompilasi 13 Desember 2026 00:28.
Device Cyclone V 5CSEMA5F31C6, clock target 50 MHz (CLOCK_50, periode 20 ns), varian `USE_SHA256 = 1`.

## Ringkasan

| Metrik | Nilai |
|---|---|
| Status kompilasi | Successful |
| Logic utilization | 1 055 / 32 070 ALM (3 %) |
| Register | 1 252 |
| Combinational ALUT | 1 284 |
| Pin I/O | 67 / 457 (15 %) |
| Block memory (M10K) | 0 |
| DSP block | 0 |
| PLL | 0 |
| Fmax (Slow 1100 mV 85 °C) | 92,93 MHz |
| Setup slack @ 50 MHz | +9,239 ns (TNS 0) |
| Hold slack | +0,296 ns (TNS 0) |

Core tidak memakai PLL, M10K, maupun DSP: semua penyimpanan (termasuk W SHA-256 dan hash PIN) adalah register biasa, dan konstanta K menjadi logika. Ini sesuai syarat portable (tanpa primitive vendor).

## Resource per modul

| Modul | ALM | Comb. ALUT | Register | Porsi ALM core |
|---|---|---|---|---|
| `de1soc_pin_lock_top` (wrapper saja) | 27,5 | 52 | 25 | – |
| `pin_lock_core` (total core) | 1 027,0 | 1 232 | 1 227 | 100 % |
| ├ `tick_gen` | 11,5 | 20 | 20 | 1,1 % |
| ├ `keypad_scanner` | 23,3 | 38 | 31 | 2,3 % |
| ├ `pin_lock_ctrl` | 150,1 | 193 | 12 | 14,6 % |
| └ `pin_lock_datapath` (tanpa SHA) | 138,6 | 186 | 297 | 13,5 % |
| &nbsp;&nbsp;└ `sha256_core` | 701,7 | 792 | 867 | 68,3 % |

## Pembacaan

- `sha256_core` mengambil sekitar 68 % ALM dan 71 % register core. Register 867 = W 512 bit + a..h 256 bit + nomor ronde, busy, done, dan sisa sinkronisasi; logikanya didominasi tujuh penjumlah 32 bit per ronde dan tabel konstanta K.
- Datapath di luar SHA berisi 297 register: hash tersimpan 256 bit, buffer PIN 16 bit, timer 15 bit, penghitung digit dan salah.
- `pin_lock_ctrl` hanya punya 12 register (state 3 bit, set_mode, dan sejenisnya), tetapi 193 ALUT. Kemungkinan besar Quartus memindahkan sebagian pembanding hash 256 bit (`digest == hash_q`) dan logika next-state ke batas modul ini saat optimasi lintas hierarki. Perlu dicek di RTL Viewer / Technology Map Viewer bila ingin dijelaskan di laporan.
- Wrapper (dekoder 7-segment, penanda LED) hanya 27,5 ALM, jadi hampir seluruh logika memang ada di core portable.
- Fmax 92,93 MHz memberi margin 1,86x di atas target 50 MHz. Jalur kritis kemungkinan rantai penjumlah ronde SHA-256 (T1 = h + Σ1(e) + Ch + K + W, lalu e = d + T1); pastikan dengan laporan `report_timing`.
- 67 pin = CLOCK_50 (1) + KEY (4) + LEDR (10) + HEX0–HEX5 (42) + GPIO_0[9:0] (10).
