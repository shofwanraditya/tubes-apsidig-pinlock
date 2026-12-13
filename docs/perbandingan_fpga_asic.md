# Perbandingan FPGA vs ASIC

RTL yang sama (`src/`, varian `USE_SHA256 = 1`, RTL final 13 Desember 2026) diimplementasikan ke dua target:

- FPGA: Intel Cyclone V 5CSEMA5F31C6 (DE1-SoC), Quartus Prime 25.1 Lite, clock 50 MHz.
- ASIC: SkyWater Sky130A, sel `sky130_fd_sc_hd`, LibreLane 3 (Classic flow), clock 40 MHz, run `RUN_2026-12-13_19-04-25`.

## Tabel perbandingan

| Aspek | FPGA (Cyclone V) | ASIC (Sky130, 130 nm) |
|---|---|---|
| Satuan logika | 1 072 ALM (3 % device), 1 305 ALUT | 13 228 sel standar (termasuk buffer, tap, fill aktif) |
| Elemen penyimpan | 1 680 register (di dalam ALM) | 1 535 flip-flop |
| Memori / DSP / PLL | 0 / 0 / 0 | tidak ada makro |
| Luas | tidak relevan (fabric sudah tersedia), 3 % chip | core 0,227 mm², die 488,0 x 498,8 µm (0,243 mm²) |
| Clock target | 50 MHz | 40 MHz |
| Slack setup terburuk | sekitar +11,7 ns (Slow 1100 mV 85 °C) | +8,66 ns (ss, 100 °C, 1,60 V) |
| Frekuensi maksimum | 121,09 MHz (Fmax, slow 85 °C) | sekitar 61 MHz di ss (25 ns - 8,66 ns = 16,3 ns); sekitar 121 MHz di tt (25 ns - 16,75 ns = 8,25 ns) |
| Hold | +0,296 ns (RTL awal) | +0,097 ns |
| Daya | belum diukur | 5,55 mW (OpenROAD, tt) |
| Verifikasi fisik | tidak diperlukan (bitstream) | DRC Magic 0, LVS clean, antenna lolos |
| Waktu proses tool | kompilasi beberapa menit | sekitar 8 menit (80 langkah) |
| Hasil akhir | bitstream `.sof`, bisa diprogram ulang | GDSII `pin_lock_core.gds` (19 MB), siap tape-out |
| Biaya perubahan desain | kompilasi ulang, gratis | fabrikasi ulang (mahal); harus benar sebelum tape-out |

Catatan: frekuensi maksimum ASIC adalah perkiraan dari slack (periode clock dikurangi slack), bukan hasil run pada periode tersebut. Hasil sintesis bisa sedikit berbeda bila target clock diubah.

## Pembacaan

1. **Ukuran.** Di FPGA desain hanya memakai 3 % ALM, karena satu ALM berisi LUT 6-input adaptif, penjumlah, dan 4 register. Di ASIC setiap gerbang menjadi sel sendiri, sehingga jumlah sel (13 228) jauh lebih besar dari jumlah ALM, tetapi luas totalnya hanya 0,24 mm².
2. **Kecepatan.** Fmax FPGA di corner lambat (121 MHz) sebanding dengan perkiraan ASIC Sky130 di corner tipikal (sekitar 121 MHz), dan sekitar dua kali perkiraan ASIC di corner terburuk ss (sekitar 61 MHz). Sky130 adalah proses 130 nm, sedangkan Cyclone V dibuat di proses 28 nm, sehingga FPGA modern masih bisa menandingi ASIC dari node lama. Signoff ASIC juga lebih konservatif karena harus lolos di semua corner proses, tegangan dan suhu (ss/tt/ff).
3. **Timing closure.** Di FPGA, RTL awal sudah lolos 50 MHz dengan margin 1,86x. Di ASIC, RTL yang sama gagal di corner ss (slack -2,1 ns pada run 1) dan butuh 7 iterasi: optimasi RTL (precompute h+K+W, ronde dua fase, digest diregister) serta penyesuaian konfigurasi. Perubahan itu juga menaikkan Fmax FPGA dari 92,9 ke 121,1 MHz.
4. **Portabilitas.** Core yang sama dipakai tanpa perubahan di kedua target. Hal yang khusus vendor (pin, clock 50 MHz, 7-segment, pull-up GPIO) hanya ada di wrapper `fpga/de1soc`, sedangkan parameter khusus ASIC (`CLK_FREQ_HZ = 40 MHz`) diberikan lewat `SYNTH_PARAMETERS` di konfigurasi LibreLane.
5. **Biaya keamanan (SHA-256).** Di ASIC, versi dengan SHA-256 berukuran 8,5 kali luas core dan 14 kali daya versi tanpa SHA (lihat `hasil_librelane.md`). Di FPGA, `sha256_core` mengambil 72 % ALM core.
