# Panduan RTL-to-GDSII dengan LibreLane

Core yang sama (`src/*.sv`, tanpa perubahan) dijalankan dengan dua konfigurasi:

| Berkas | Varian | Ukuran die |
|---|---|---|
| `config.json` | utama, PIN disimpan sebagai hash SHA-256 | relatif, utilisasi core 40% (sekitar 6–7 ribu sel) |
| `config_tanpa_sha.json` | pembanding, `USE_SHA256=0` lewat `SYNTH_PARAMETERS` | 180 x 180 µm (Sky130), 300 x 300 µm (GF180) |

Keduanya memakai clock 20 ns (50 MHz). Membandingkan dua run ini menunjukkan berapa biaya keamanan hash dalam sel, luas, daya, dan timing.

## 1. Instalasi (Windows)

LibreLane berjalan di Linux, jadi di Windows pakai WSL2.

1. PowerShell (admin): `wsl --install -d Ubuntu`, lalu restart.
2. Di Ubuntu WSL, pasang Nix sesuai panduan resmi LibreLane (cara yang direkomendasikan di ketentuan tubes), termasuk cache biner FOSSi agar tidak mengompilasi dari nol.
3. Clone LibreLane, masuk ke foldernya, jalankan `nix-shell`. Shell ini berisi Yosys, OpenROAD, OpenSTA, Magic, Netgen, dan KLayout.

Alternatif bila sudah ada Docker Desktop: `pip install librelane`, lalu jalankan dengan opsi `--dockerized`.

Ikuti versi petunjuk di dokumentasi resmi LibreLane, karena langkah instalasinya bisa berubah antar versi.

## 2. Menjalankan flow

Dari dalam `nix-shell`, salin atau akses repo ini (misal dari `/mnt/c/Users/LENOVO/...`), lalu:

```sh
cd <repo>/librelane
librelane --pdk sky130A config.json
librelane --pdk sky130A config_tanpa_sha.json   # pembanding
```

Untuk perbandingan lintas PDK (fitur opsional):

```sh
librelane --pdk gf180mcuD config.json
```

Hasil ada di `librelane/runs/RUN_<tanggal-jam>/`. Ketentuan tubes meminta folder run terbaru ikut dikumpulkan.

Melihat GDS di KLayout:

```sh
librelane --last-run --flow OpenInKLayout config.json
```

## 3. Bila ada masalah

| Gejala | Tindakan |
|---|---|
| Gagal di PDN / "no straps" | perbesar `DIE_AREA` (misal 220 x 220) atau kecilkan `PDN_VPITCH`/`PDN_HPITCH` |
| Utilisasi atau congestion terlalu tinggi | turunkan `PL_TARGET_DENSITY_PCT` atau perbesar die |
| Error baca SystemVerilog di Yosys | tambahkan `"USE_SLANG": true` di `config.json` |
| Pelanggaran antena | biasanya diperbaiki otomatis oleh dioda; laporkan jumlah sebelum/sesudah |
| Hold violation | flow melakukan perbaikan hold; laporkan slack akhir |

## 4. Yang dibaca dari log (rubrik 25%)

Nama folder step memakai nomor urut dan bisa sedikit berbeda antar versi; cari dengan nama step-nya.

| Sumber | Berkas yang dicari | Yang dilaporkan | Pertanyaan yang dijawab |
|---|---|---|---|
| Yosys | `*-yosys-synthesis/reports/stat*.rpt` | jumlah sel per jenis, flip-flop, luas sel | bagian RTL mana yang paling banyak sel (perkiraan: `sha256_core`, yaitu jendela W 512 bit, register a..h, tujuh penjumlah 32 bit, dan register hash 256 bit) |
| OpenSTA | `*-openroad-sta*/**/summary.rpt`, `max.rpt`, `min.rpt` | WNS/TNS setup dan hold, critical path, clock maksimum | sel dan net apa yang membentuk critical path (perkiraan: rantai penjumlah T1 = h + Σ1(e) + Ch + K + W lalu e = d + T1 di `sha256_core`) |
| OpenROAD floorplan/placement | `metrics.csv`, log floorplan | die/core size, utilisasi, kerapatan | luas ditentukan logika, I/O, atau routing |
| OpenROAD power | `*-openroad-sta*/**/power.rpt` | daya internal, switching, leakage | blok mana yang dominan dan mengapa (clock ke sekitar 1100 flip-flop; SHA hanya aktif 129 siklus per tekan `#`, sehingga daya clock tree dan register kemungkinan dominan) |
| Routing & signoff | `*-magic-drc`, `*-klayout-drc`, `*-netgen-lvs`, antena | wirelength, DRC, LVS, antena | layout bersih atau tidak, asal pelanggaran |

Ringkasan semua angka juga ada di `runs/<RUN>/final/metrics.csv` dan `metrics.json`.

## 5. Tabel FPGA vs ASIC (untuk BAB VI)

| Metrik | FPGA DE1-SoC (Cyclone V) | ASIC Sky130 HD | ASIC Sky130 tanpa SHA | ASIC GF180MCU (opsional) |
|---|---|---|---|---|
| Logika | ALM: … | jumlah sel: … | jumlah sel: … | jumlah sel: … |
| Register | … | flip-flop: … | … | … |
| Luas | – | die …, core … µm² | … | … |
| Clock target | 50 MHz | 50 MHz | 50 MHz | 50 MHz |
| Fmax / slack | Fmax … MHz | slack setup … ns → f_max ≈ 1 / (20 ns − slack) | … | … |
| Daya | PowerPlay … mW | internal/switching/leakage … | … | … |
| Critical path | dari Timing Analyzer | dari OpenSTA (nama sel) | … | … |
