# Hasil RTL-to-GDSII LibreLane

## Run 1: `RUN_2026-12-13_17-43-34` (Sky130A, sky130_fd_sc_hd, clock 20 ns, varian SHA-256)

Konfigurasi: `config.json` versi awal (strategi sintesis default AREA 0, RTL SHA-256 tanpa pre-compute).

### Signoff

| Pemeriksaan | Hasil |
|---|---|
| Magic DRC | 0 error |
| KLayout DRC | 0 error |
| LVS (Netgen) | clean (0 device/net/pin mismatch) |
| Antena | passed |
| Routing DRC (iterasi akhir) | 0 (66 → 1 → 4 → 0 → 0) |

### Timing (setup worst slack per corner, periode 20 ns)

| Corner | Setup WS (ns) | Perkiraan f_max |
|---|---|---|
| nom_tt_025C_1v80 | +8,914 | ≈ 90 MHz |
| min_tt_025C_1v80 | +9,125 | |
| max_tt_025C_1v80 | +8,686 | ≈ 88 MHz |
| nom_ff_n40C_1v95 | +12,647 | ≈ 136 MHz |
| nom_ss_100C_1v60 | −1,705 | ≈ 46 MHz |
| max_ss_100C_1v60 | −2,116 (terburuk) | ≈ 45 MHz |

Setup TNS = −33,68 ns (semua di corner ss). Hold WS = +0,103 ns (aman di semua corner).
f_max ≈ 1 / (20 ns − slack).

Pembacaan: pada kondisi tipikal (tt, 25 °C, 1,8 V) target 50 MHz tercapai dengan margin besar. Pada kondisi terburuk (ss, 100 °C, 1,6 V) jalur kritis ronde SHA-256 (penjumlah T1 = h + Σ1(e) + Ch + K + W lalu e = d + T1 / a = T1 + T2) lebih panjang dari 20 ns.

### Pelanggaran desain (design rule)

| Item | Jumlah |
|---|---|
| Max slew (total, terburuk max_ss) | 880 (tt: 49–91, ff: 9–21, ss: 529–880) |
| Max cap | 4 |
| Max fanout | 16 |
| Floating net | 2 |

Net `clk` memiliki fanout 1118 terminal (ditangani CTS: 196 clock buffer + 16 clock inverter).

### Luas dan sel

| Metrik | Nilai |
|---|---|
| Die | 447,49 × 458,21 µm (≈ 0,205 mm²) |
| Core area | 189 782 µm² |
| Utilisasi sel | 51,5 % |
| Sel standar (tanpa filler/tap) | 10 412 |
| Sel sekuensial (flip-flop) | 1 117 |
| Sel kombinasional multi-input | 4 570 |
| Inverter | 243 |
| Buffer perbaikan timing | 1 590 (setup buffer 40, hold buffer 875) |
| Clock buffer / inverter | 196 / 16 |
| Antenna diode | 7 |
| Filler / tap cell | 26 990 / 2 673 |

### Daya dan routing

| Metrik | Nilai |
|---|---|
| Daya total (corner nominal) | 4,84 mW |
| Wirelength akhir | 242 019 µm |
| Wirelength global route | 367 362 µm |
| Kawat terpanjang | 1 142,69 µm |

## Run 2: `RUN_2026-12-13_17-59-15`

Semua metrik identik dengan run 1 (WS −2,116 ns, 10 412 sel). Berkas RTL dan config baru belum tersalin ke folder WSL, jadi run ini memakai input yang sama dan tidak dipakai di laporan.

Jalur kritis run 1/2 (max_ss_100C_1v60), dibaca dari `max.rpt`: berawal dari flip-flop `rnd_q[5]` (nomor ronde SHA-256), melewati dua tingkat buffer fanout (fanout391, fanout390), inverter, dua buffer fanout lagi (fanout287, fanout286), lalu dekoder tabel konstanta K (nor2, a22o, a31o, o22a) dan rantai penjumlah (xnor2, and4, a2111o, a31o, a21o, xor2) menuju register kerja. Artinya jalur kritis bukan hanya penjumlah, tetapi juga dekoder K yang dikendalikan rnd_q bersama fanout besar.

Pelanggar max slew terbesar adalah net fanout tinggi (fanout77/67/72/60/..., slew ≈ 2,03 ns, batas 0,75 ns) di corner ss.

## Run 3: `RUN_2026-12-13_18-11-12` (RTL hkw_q + k_q, SYNTH_STRATEGY DELAY 1)

| Metrik | Run 1 | Run 3 |
|---|---|---|
| Setup WS terburuk (max_ss) | −2,116 ns | −2,743 ns |
| Setup WS nom_tt | +8,914 ns | +8,509 ns |
| Setup WS nom_ss | −1,705 ns | −2,235 ns |
| Setup TNS | −33,68 ns | −32,98 ns |
| Hold WS | +0,103 ns | +0,096 ns |
| Max slew violation | 880 | 2 399 |
| Max cap violation | 4 | 25 |
| Sel standar | 10 412 | 12 748 |
| Flip-flop | 1 117 | 1 181 (+64: hkw_q dan k_q) |
| Die | 447,5 × 458,2 µm | 480,3 × 491,0 µm |
| Daya | 4,84 mW | 5,31 mW |
| Wirelength | 242 019 µm | 354 468 µm |
| DRC / LVS | 0 / clean | 0 / clean |

Run 3 justru lebih buruk. Jalur kritisnya kini berawal dari `e_q[5]` dan melewati dua buffer fanout `clkdlybuf4s25_1` (masing-masing ≈ 1,76 ns) sebelum masuk logika Σ1/Ch dan penjumlah. Sel `clkdlybuf4s*`, `dlymetal6s*`, dan `dlygate4sd*` adalah sel delay yang dirancang untuk memperbaiki hold, tetapi resizer juga memakainya sebagai buffer fanout sehingga menambah ≈ 3,5 ns pada jalur setup dan menghasilkan slew ≈ 2 ns. Strategi DELAY 1 memperbanyak sel dan kawat sehingga masalah ini makin parah.

## Run 4: `RUN_2026-12-13_18-22-29` (RTL hkw_q + k_q, strategi default, sel delay dikecualikan)

| Metrik | Run 1 | Run 3 | Run 4 |
|---|---|---|---|
| Setup WS terburuk (max_ss) | −2,116 ns | −2,743 ns | **−0,645 ns** |
| Setup WS nom_ss | −1,705 ns | −2,235 ns | −0,503 ns |
| Setup WS nom_tt | +8,914 ns | +8,509 ns | **+9,995 ns** |
| Setup WS nom_ff | +12,647 ns | +12,671 ns | +13,879 ns |
| Setup TNS | −33,68 ns | −32,98 ns | −9,22 ns |
| Hold WS | +0,103 ns | +0,096 ns | +0,096 ns |
| Max slew violation | 880 | 2 399 | 568 |
| Max cap violation | 4 | 25 | 4 |
| Sel standar | 10 412 | 12 748 | 11 376 |
| Flip-flop | 1 117 | 1 181 | 1 181 |
| Die | 447,5 × 458,2 µm | 480,3 × 491,0 µm | 454,9 × 465,6 µm |
| Core area | 189 782 µm² | 219 511 µm² | 196 604 µm² |
| Daya | 4,84 mW | 5,31 mW | 5,18 mW |
| Wirelength | 242 019 µm | 354 468 µm | 244 045 µm |
| DRC / LVS | 0 / clean | 0 / clean | 0 / clean |

Mengecualikan sel delay memperbaiki slack terburuk sebesar 1,47 ns dibanding run 1 (2,10 ns dibanding run 3). Pada corner tt, f_max naik dari ≈ 90 MHz ke ≈ 100 MHz.

Jalur kritis run 4 (max_ss): `d_q[1]` → rantai penjumlah e = d + T1 (a2111o, a31o, a21o, or4, o211a, o21a, ..., lalu tiga `or4_2` berturutan masing-masing ≈ 1,7 ns). Sisa pelanggaran kini murni struktur penjumlah carry (sel `or4` sangat lambat di corner ss), bukan lagi buffer.

## Run 5: SYNTH_ADDER_TYPE = CSA (gagal, dikembalikan)

RUN_2026-12-13_18-34-06. Di Yosys, opsi "CSA" memetakan penjumlahan ke rantai sel full adder `sky130_fd_sc_hd__fa_2` (ripple carry, sekitar 0,76 ns per bit di corner ss), sehingga jauh lebih lambat.

| Metrik | Run 4 | Run 5 (CSA) |
|---|---|---|
| WS setup max_ss | -0,645 ns | -11,308 ns |
| WS setup nom_tt | +9,995 ns | +4,702 ns |
| TNS | -9,22 ns | -429,96 ns |
| Slew violation | 568 | 648 |
| Sel standar | 11376 | 11322 |
| Die | 454,9 x 465,6 um | 471,4 x 482,1 um |
| Daya | 5,18 mW | 5,24 mW |
| DRC / LVS | 0 / clean | 0 / clean |

Kesimpulan: adder bawaan Yosys (default) lebih cepat untuk desain ini, jadi `SYNTH_ADDER_TYPE` dihapus.

## Run 6: target clock 40 MHz, RTL run 4

RUN_2026-12-13_18-46-46. `CLOCK_PERIOD = 25` ns, `CLK_FREQ_HZ = 40 MHz`, adder default.

| Metrik | Run 4 (20 ns) | Run 6 (25 ns) |
|---|---|---|
| WS setup max_ss | -0,645 ns | -0,958 ns |
| WS setup nom_ss | -0,503 ns | -0,731 ns |
| WS setup nom_tt | +9,995 ns | +13,266 ns |
| WS setup nom_ff | +13,879 ns | +17,844 ns |
| TNS | -9,22 ns | -11,81 ns |
| Hold WS | +0,096 ns | +0,101 ns |
| Slew / cap / fanout violation | 568 / 4 / 16 | 560 / 3 / 16 |
| Sel standar / FF | 11376 / 1181 | 11354 / 1181 |
| Die | 454,9 x 465,6 um | 454,5 x 465,2 um |
| Daya | 5,18 mW | 4,23 mW |
| DRC / LVS | 0 / clean | 0 / clean |

Analisis: melonggarkan clock tidak cukup, karena jalur terpanjang ikut memanjang (sekitar 21,9 ns di ss). Jalur kritis kini berawal dari `f_q[2]` dan melewati rantai sel `or4_2` (masing-masing 1,4 sampai 1,9 ns di ss): ini adalah penjumlah digest `f_q + H0` yang bersifat kombinasional, langsung diikuti pembanding `digest == hash_q` di datapath dan logika FSM. Jadi ada dua jalur panjang: ronde SHA (d + T1) dan digest-ke-pembanding.

## Run 7: SHA-256 dua fase + digest diregister (direncanakan)

Perubahan RTL `sha256_core.sv`:
- Satu ronde dipecah menjadi 2 clock: fase 0 menyimpan T1, T2 dan W[t+16] ke register (`t1_q`, `t2_q`, `wn_q`); fase 1 menghitung `a = T1 + T2`, `e = d + T1` dan menggeser register.
- Digest akhir (a..h + H0) dihitung di siklus finalisasi dan disimpan di register `digest`, sehingga penjumlah digest terpisah dari pembanding PIN.
- Latensi hash 64 → 129 siklus (3,2 us di 40 MHz); fungsi tidak berubah.

Verifikasi ulang: `sha256_core_tb` 44 vektor/221 pemeriksaan PASS (cek 129 siklus), `pin_lock_core_tb` kedua varian 574 vektor/3357 pemeriksaan PASS, coverage 8/8 state, 15/15 transisi, 4/4 state scanner, Verilator lint bersih. Yosys generik: kedalaman logika terpanjang sha256_core 72 → 67 level, flip-flop bertambah sekitar 350 (register T1/T2/W/digest).

Konfigurasi tetap seperti run 6 (25 ns, 40 MHz).

Hasil run 7 diisi setelah dijalankan.
