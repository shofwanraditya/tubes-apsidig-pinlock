# Hasil Implementasi FPGA (DE1-SoC)

Quartus Prime 25.1std.0 Build 1129 SC Lite Edition, kompilasi 13 Desember 2026 20:09 (RTL final: `sha256_core` dua fase + digest diregister).
Device Cyclone V 5CSEMA5F31C6, clock target 50 MHz (CLOCK_50, periode 20 ns), varian `USE_SHA256 = 1`.

## Ringkasan

| Metrik | RTL awal (13 Des 00:28) | RTL final (13 Des 20:09) |
|---|---|---|
| Status kompilasi | Successful | Successful |
| Logic utilization | 1 055 / 32 070 ALM (3 %) | 1 072 / 32 070 ALM (3 %) |
| Register | 1 252 | 1 680 |
| Combinational ALUT | 1 284 | 1 305 |
| Pin I/O | 67 / 457 (15 %) | 67 / 457 (15 %) |
| Block memory (M10K) / DSP / PLL | 0 / 0 / 0 | 0 / 0 / 0 |
| Fmax (Slow 1100 mV 85 °C) | 92,93 MHz | **121,09 MHz** |
| Setup slack @ 50 MHz | +9,239 ns | sekitar +11,7 ns (20 ns - 8,26 ns) |
| Latensi hash SHA-256 | 64 siklus (1,28 us) | 129 siklus (2,58 us) |

Core tidak memakai PLL, M10K, maupun DSP: semua penyimpanan (termasuk W SHA-256 dan hash PIN) adalah register biasa, dan konstanta K menjadi logika. Ini sesuai syarat portable (tanpa primitive vendor).

## Resource per modul (RTL final)

| Modul | ALM | Comb. ALUT | Register | Porsi ALM core |
|---|---|---|---|---|
| `de1soc_pin_lock_top` (wrapper saja) | 27,5 | 53 | 27 | – |
| `pin_lock_core` (total core) | 1 044,0 | 1 252 | 1 653 | 100 % |
| ├ `tick_gen` | 11,2 | 20 | 19 | 1,1 % |
| ├ `keypad_scanner` | 25,6 | 41 | 29 | 2,5 % |
| ├ `pin_lock_ctrl` | 112,3 | 183 | 10 | 10,8 % |
| └ `pin_lock_datapath` (tanpa SHA) | 139,3 | 180 | 302 | 13,3 % |
| &nbsp;&nbsp;└ `sha256_core` | 754,1 | 825 | 1 293 | 72,2 % |

## Pembacaan

- Perubahan `sha256_core` untuk timing ASIC (ronde dua fase: register T1, T2, W[t+16]; digest 256 bit diregister) menambah sekitar 430 register di FPGA, tetapi ALM hanya naik 17 (1,6 %). Alasannya, di Cyclone V setiap ALM sudah memiliki 4 register; register tambahan "menumpang" di ALM yang logikanya sudah terpakai.
- Fmax naik dari 92,93 ke 121,09 MHz (+30 %) karena jalur kombinasional terpanjang dipotong oleh register pipeline. Ini menunjukkan optimasi yang dibuat untuk ASIC juga menguntungkan FPGA.
- `sha256_core` mengambil sekitar 72 % ALM dan 78 % register core: W 512 bit, a..h 256 bit, digest 256 bit, T1/T2/W baru 96 bit, hkw/K 64 bit, kendali ronde.
- Datapath di luar SHA berisi 302 register: hash tersimpan 256 bit, buffer PIN 16 bit, timer, penghitung digit dan salah.
- `pin_lock_ctrl` hanya 10 register (state 3 bit, set_mode, dll.), tetapi 183 ALUT. Kemungkinan Quartus memindahkan sebagian pembanding hash 256 bit (`digest == hash_q`) ke batas modul ini saat optimasi lintas hierarki.
- Jumlah register FPGA (1 653 di core) sedikit lebih besar dari flip-flop ASIC (1 535) karena Quartus dapat menduplikasi register ber-fanout tinggi dan memetakan reset/enable secara berbeda.
- Wrapper (dekoder 7-segment, LED) hanya 27,5 ALM, jadi hampir seluruh logika memang ada di core portable.
- 67 pin = CLOCK_50 (1) + KEY (4) + LEDR (10) + HEX0–HEX5 (42) + GPIO_0[9:0] (10).
- Daya FPGA belum diukur. Opsional: Processing → Power Analyzer Tool (estimasi, butuh toggle rate atau file .vcd).
