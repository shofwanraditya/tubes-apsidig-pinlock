# Spesifikasi dan Arsitektur: Portable Core Kunci PIN Keypad

Bahan untuk BAB III (Spesifikasi) dan BAB IV (Perancangan Sistem).

## 1. Kegunaan nyata

Pengguna: pintu ruangan, loker, atau brankas yang dibuka dengan PIN. Kebutuhan pengguna diterjemahkan menjadi:

| Kebutuhan pengguna | Kebutuhan teknis |
|---|---|
| Hanya orang yang tahu PIN yang bisa membuka | PIN 4 digit BCD, dibandingkan penuh (panjang dan isi) |
| Tahan tebak-tebakan PIN | Maksimal 3 kali salah, lalu lockout 30 s dan alarm |
| Pintu tidak tertinggal terbuka | Relock otomatis setelah 5 s, atau tombol D / * |
| PIN bisa diganti pemilik | Mode SET_PIN (tombol A) hanya saat terbuka |
| PIN tidak tersimpan dalam bentuk asli | Yang disimpan hanya hash SHA-256(SALT ‖ PIN), 256 bit |
| Tombol mekanik memantul | Debounce 20 ms, satu tekanan = satu kejadian |
| Input tidak ditinggal setengah jalan | Batas idle input 10 s |

## 2. Spesifikasi fungsi

Tata letak keypad 4x4:

```
 1  2  3  A        A = masuk mode ganti PIN (saat terbuka)
 4  5  6  B        B, C = tidak dipakai
 7  8  9  C        D = kunci kembali segera (saat terbuka)
 *  0  #  D        * = hapus / batal,  # = enter / konfirmasi
```

Alur pengguna:

1. Terkunci (IDLE). Ketik digit; tampilan menunjukkan jumlah digit tanpa menampilkan angkanya.
2. Tekan `#`. PIN benar membuka kunci (UNLOCKED); PIN salah menampilkan error 1,5 s (WRONG).
3. Salah ke-3 berturut-turut masuk LOCKOUT 30 s: semua tombol diabaikan dan alarm menyala.
4. Saat terbuka: `A` masuk SET_PIN; ketik 4 digit baru lalu `#` untuk menyimpan, `*` untuk batal.
5. Digit kelima dan seterusnya diabaikan. `#` dengan PIN kurang dari 4 digit dihitung salah (di ENTRY) atau diabaikan (di SET_PIN).

## 3. Target dan batasan

| Item | Nilai |
|---|---|
| Target clock | 50 MHz (periode 20 ns), sama di FPGA dan ASIC |
| Jumlah pin I/O core | 26 (lihat Tabel 5) |
| PDK | Sky130A, pustaka sel `sky130_fd_sc_hd` (opsional: GF180MCU untuk perbandingan lintas PDK) |
| Prioritas PPA | 1. Area, 2. Daya, 3. Kecepatan. Aplikasi kunci pintu tidak butuh clock tinggi; die kecil dan daya rendah lebih penting |
| Penyimpanan | Hanya flip-flop (tanpa SRAM macro, tanpa IP vendor) |
| Penyimpanan PIN | Hash SHA-256 dengan salt 8 byte `APSISDIG` (parameter `USE_SHA256 = 1`); varian tanpa hash (`USE_SHA256 = 0`) dipertahankan sebagai pembanding biaya keamanan |
| PIN awal | 1234 (parameter `DEFAULT_PIN`), kembali ke nilai ini setelah reset |

Parameter core (dapat diubah tanpa mengubah RTL):

| Parameter | Default | Nilai simulasi | Arti |
|---|---|---|---|
| `CLK_FREQ_HZ` | 50 000 000 | 20 000 | frekuensi clock |
| `PIN_LEN` | 4 | 4 | jumlah digit PIN |
| `DEFAULT_PIN` | 16'h1234 | 16'h1234 | PIN setelah reset |
| `MAX_TRIES` | 3 | 3 | salah sebelum lockout |
| `DEB_MS` | 20 | 5 | waktu debounce |
| `ENTRY_TO_MS` | 10 000 | 400 | batas idle input |
| `UNLOCK_MS` | 5 000 | 300 | lama terbuka |
| `ERR_MS` | 1 500 | 150 | lama tampilan error |
| `LOCK_MS` | 30 000 | 600 | lama lockout |
| `USE_SHA256` | 1 | 1 dan 0 | 1 = simpan hash PIN, 0 = simpan PIN langsung |
| `SALT` | 64'h4150534953444947 | sama | salt "APSISDIG" di depan PIN |
| `DEFAULT_HASH` | SHA-256("APSISDIG1234") | sama | hash PIN awal, dihitung dengan `tb/golden/sha256_vectors.py` |

## 4. Diagram blok dan partisi datapath / control

```
                         pin_lock_core (portable)
  clk, rst_n ─┬──────────────────────────────────────────────────────────┐
              │  ┌──────────┐ tick_ms                                    │
              ├─►│ tick_gen │───────┬──────────────────┐                 │
              │  └──────────┘       │                  │                 │
              │  ┌──────────────────▼─┐ key_valid ┌────▼─────────────┐   │
 kp_col_n[3:0]──►│  keypad_scanner    │──────────►│  pin_lock_ctrl   │──►│ state, unlock,
 kp_row_n[3:0]◄──│ sync, scan, debounce│ key_code │ (CONTROL: FSM)   │   │ alarm, error
              │  │  decode (FSM 4 st.) │─────┬───►│                  │   │
              │  └─────────────────────┘     │    └──┬───────────▲───┘   │
              │                              │ kendali│     status│       │
              │                              │  ┌─────▼───────────┴───┐   │
              │                              └─►│ pin_lock_datapath   │──►│ entry_cnt, tries
              │                                 │ (DATAPATH)          │   │
              │                                 │ buffer PIN, reg PIN,│   │
              │                                 │ komparator, counter │   │
              │                                 │ salah, timer ms     │   │
              │                                 │ ┌─────────────────┐ │   │
              │                                 │ │  sha256_core    │ │   │
              │                                 │ │ 64 ronde/64 clk │ │   │
              │                                 │ └─────────────────┘ │   │
              │                                 └─────────────────────┘   │
              └──────────────────────────────────────────────────────────┘
```

Sinyal kendali ctrl → datapath: `clr_entry`, `push_digit`, `save_pin`, `inc_tries`, `clr_tries`, `tmr_clr`, `tmr_sel[1:0]`, `hash_start`.
Sinyal status datapath → ctrl: `pin_match`, `entry_full`, `tries_last`, `tmr_done`, `hash_done`.

## 5. FSM utama (`pin_lock_ctrl`)

State (enum `state_t`, 3 bit):

| Kode | State | Keluaran | Batas waktu |
|---|---|---|---|
| 0 | `S_IDLE` | terkunci | tidak ada |
| 1 | `S_ENTRY` | terkunci | `ENTRY_TO_MS` sejak digit terakhir |
| 2 | `S_CHECK` | terkunci (1 siklus) | tidak ada |
| 3 | `S_UNLOCKED` | `unlock = 1` | `UNLOCK_MS` |
| 4 | `S_WRONG` | `error = 1` | `ERR_MS` |
| 5 | `S_LOCKOUT` | `alarm = 1` | `LOCK_MS` |
| 6 | `S_SET_PIN` | terbuka secara logis, menunggu PIN baru | `ENTRY_TO_MS` sejak digit terakhir |
| 7 | `S_HASH` | terkunci, menunggu `sha256_core` (sekitar 131 siklus, 2,6 µs di 50 MHz) | tidak ada |

Register tambahan di control path: `set_mode_q` (0 = hash untuk verifikasi, 1 = hash untuk PIN baru).

Tabel transisi:

| No | Dari | Kondisi | Ke | Aksi datapath |
|---|---|---|---|---|
| T1 | IDLE | digit | ENTRY | clr_entry, push_digit |
| T2 | ENTRY | digit | ENTRY | push_digit (diabaikan bila penuh) |
| T3 | ENTRY | `*` | IDLE | clr_entry |
| T4 | ENTRY | `#` | HASH | hash_start, set_mode = 0 |
| T5 | ENTRY | timeout | IDLE | clr_entry |
| T6 | CHECK | pin_match | UNLOCKED | clr_entry, clr_tries |
| T7 | CHECK | !pin_match & tries_last | LOCKOUT | clr_entry, inc_tries |
| T8 | CHECK | !pin_match & !tries_last | WRONG | clr_entry, inc_tries |
| T9 | WRONG | timeout | IDLE | |
| T10 | LOCKOUT | timeout | IDLE | clr_tries |
| T11 | UNLOCKED | `D` atau `*` | IDLE | |
| T12 | UNLOCKED | timeout | IDLE | |
| T13 | UNLOCKED | `A` | SET_PIN | clr_entry |
| T14 | SET_PIN | digit | SET_PIN | push_digit |
| T15 | SET_PIN | `#` & entry_full | HASH | hash_start, set_mode = 1 |
| T16 | SET_PIN | `*` | UNLOCKED | clr_entry |
| T17 | SET_PIN | timeout | IDLE | clr_entry |
| T18 | HASH | hash_done & set_mode = 0 | CHECK | |
| T19 | HASH | hash_done & set_mode = 1 | IDLE | save_pin (simpan digest), clr_entry |

Timer dinolkan (`tmr_clr`) setiap kali state berubah atau ada digit baru.

```mermaid
stateDiagram-v2
    [*] --> S_IDLE
    S_IDLE --> S_ENTRY : digit
    S_ENTRY --> S_ENTRY : digit
    S_ENTRY --> S_IDLE : * / timeout
    S_ENTRY --> S_HASH : #
    S_HASH --> S_CHECK : hash_done (verifikasi)
    S_HASH --> S_IDLE : hash_done (PIN baru disimpan)
    S_CHECK --> S_UNLOCKED : cocok
    S_CHECK --> S_WRONG : salah
    S_CHECK --> S_LOCKOUT : salah ke-MAX_TRIES
    S_WRONG --> S_IDLE : ERR_MS
    S_LOCKOUT --> S_IDLE : LOCK_MS
    S_UNLOCKED --> S_IDLE : D / * / UNLOCK_MS
    S_UNLOCKED --> S_SET_PIN : A
    S_SET_PIN --> S_SET_PIN : digit
    S_SET_PIN --> S_HASH : # (PIN lengkap)
    S_SET_PIN --> S_IDLE : timeout
    S_SET_PIN --> S_UNLOCKED : *
```

## 6. FSM pemindai keypad (`keypad_scanner`)

| State | Perilaku | Pindah ke |
|---|---|---|
| `SC_SCAN` | setiap 1 ms pindah baris; bila ada kolom rendah, tangkap pola kolom | `SC_DEBOUNCE` |
| `SC_DEBOUNCE` | pola harus tetap sama selama `DEB_MS` | `SC_HELD` (keluarkan `key_valid`), atau `SC_SCAN` bila berubah |
| `SC_HELD` | tunggu semua kolom tinggi | `SC_RELEASE` |
| `SC_RELEASE` | kolom harus tinggi selama `DEB_MS` | `SC_SCAN`, atau `SC_HELD` bila memantul |

Input kolom disinkronkan dengan 2 flip-flop. Tekanan dua kolom sekaligus tidak menghasilkan `key_valid`.

## 6b. Modul SHA-256 (`sha256_core`)

Untuk apa: register PIN tidak lagi menyimpan PIN asli. Saat PIN dimasukkan, core menghitung SHA-256 dari `SALT ‖ digit PIN (ASCII)` lalu membandingkan hasilnya dengan hash tersimpan. Saat ganti PIN, yang disimpan adalah hash PIN baru. Bila isi register dibaca (misalnya lewat scan chain atau probing), yang terlihat hanya hash.

Arsitektur: iteratif, satu ronde per DUA clock (fase 0 menghitung T1, T2 dan W[t+16] ke register; fase 1 memperbarui a..h dan jendela W), 64 ronde, ditambah 1 siklus finalisasi yang menyimpan digest ke register, total 129 siklus. Pemecahan ini dibuat untuk menutup timing ASIC di corner ss Sky130 (lihat `hasil_librelane.md`, run 4 sampai 7). Jumlah h + K[t] + W[t] juga dihitung satu ronde lebih awal (register `hkw_q`). Message schedule disimpan sebagai jendela geser 16 kata (512 bit) sehingga tidak perlu memori 64 kata. Konstanta K berupa tabel logika (portable, tanpa ROM vendor). Hanya satu blok yang didukung, cukup untuk salt 8 byte + PIN sampai 47 digit.

Format pesan untuk PIN 4 digit (96 bit) dalam satu blok 512 bit:

| Bit blok | Isi |
|---|---|
| 511..448 | SALT = "APSISDIG" |
| 447..416 | 4 digit PIN dalam ASCII (`0x30 + digit`), digit pertama di depan |
| 415 | bit `1` penutup |
| 414..64 | nol |
| 63..0 | panjang pesan = 96 |

Antarmuka: `start`, `block[511:0]` → `busy`, `done` (pulsa), `digest[255:0]` (register, stabil sampai hash berikutnya selesai).

Batasan yang perlu disebut di laporan:
- SHA-256 adalah fungsi hash satu arah, bukan enkripsi. Data yang di-hash tidak bisa dikembalikan ke bentuk aslinya, jadi modul ini cocok untuk menyimpan password/PIN, tetapi tidak untuk menyimpan data pengguna yang nanti perlu dibaca lagi. Untuk itu diperlukan cipher seperti AES atau XTEA.
- PIN 4 digit hanya punya 10 000 kemungkinan, sehingga hash-nya bisa ditebak dengan mencoba semua kombinasi bila hash dan salt bocor. Salt mencegah tabel siap pakai (rainbow table), tetapi perlindungan utama terhadap tebak-tebakan tetap lockout 3 kali salah.

Biaya area (sintesis Yosys generik, sebelum pemetaan ke sel PDK):

| Varian | Sel logika | Flip-flop |
|---|---|---|
| `USE_SHA256 = 0` (PIN langsung) | 675 | 100 |
| `USE_SHA256 = 1` (hash SHA-256) | 6 858 | 1 115 |

Hash membuat core sekitar 10 kali lebih besar. Sumber utamanya: jendela W 512 bit, register kerja a..h 256 bit, register hash tersimpan 256 bit, dan tujuh penjumlah 32 bit per ronde. Angka ini nanti dibandingkan lagi dengan hasil LibreLane (`config.json` vs `config_tanpa_sha.json`).

## 7. Hierarki modul dan tabel antarmuka

```
de1soc_pin_lock_top        (wrapper FPGA, khusus DE1-SoC)  fpga/de1soc/
└── pin_lock_core          (core portable)                 src/
    ├── tick_gen
    ├── keypad_scanner
    ├── pin_lock_ctrl
    └── pin_lock_datapath
        └── sha256_core    (bila USE_SHA256 = 1)
```

Tabel antarmuka core `pin_lock_core` (26 pin):

| Port | Arah | Lebar | Keterangan |
|---|---|---|---|
| `clk` | in | 1 | clock sistem |
| `rst_n` | in | 1 | reset asinkron aktif rendah |
| `kp_row_n` | out | 4 | baris keypad, aktif rendah |
| `kp_col_n` | in | 4 | kolom keypad, aktif rendah, butuh pull-up |
| `unlock` | out | 1 | 1 = relay/solenoid terbuka |
| `alarm` | out | 1 | 1 = lockout |
| `error` | out | 1 | 1 = PIN salah |
| `state` | out | 3 | kode state FSM |
| `entry_cnt` | out | 3 | jumlah digit di buffer |
| `tries` | out | 2 | jumlah salah berturut-turut |
| `key_valid` | out | 1 | pulsa tombol diterima |
| `key_code` | out | 4 | kode tombol terakhir |

Tabel antarmuka wrapper `de1soc_pin_lock_top`:

| Port | Arah | Lebar | Keterangan |
|---|---|---|---|
| `CLOCK_50` | in | 1 | osilator 50 MHz board |
| `KEY` | in | 4 | `KEY[0]` = reset |
| `GPIO_0[3:0]` | inout | 4 | baris keypad (open-drain) |
| `GPIO_0[7:4]` | inout | 4 | kolom keypad (pull-up internal) |
| `GPIO_0[8]` | inout | 1 | relay / solenoid |
| `GPIO_0[9]` | inout | 1 | buzzer |
| `LEDR` | out | 10 | [0] unlock, [1] error, [2] alarm, [3] tombol, [6:4] state, [8:7] tries |
| `HEX5..HEX0` | out | 6x7 | `P ----`, `OPEn`, `Err  n`, `LOC`, `S ----` |

## 8. Golden model dan verifikasi

- `tb/golden/sha256_vectors.py` memakai `hashlib` sebagai referensi SHA-256. Script ini membuat 44 vektor uji untuk `sha256_core_tb.sv` (pesan kosong, "abc" dari FIPS 180-4, pesan 55 byte, dan 40 pesan acak), dan juga menghitung `DEFAULT_HASH`.
- `tb/golden/pin_lock_model.py` adalah model referensi level kejadian (tombol pada waktu t, atau waktu berjalan). Model menghitung state, jumlah digit, dan jumlah salah yang diharapkan.
- Generator menyusun 26 skenario terarah (setiap state dan transisi) ditambah 250 operasi acak (seed 2026), lalu menulis `tb/vectors/pin_lock_vectors.txt` dan versi yang mudah dibaca `pin_lock_vectors_readable.txt`.
- Testbench `tb/pin_lock_core_tb.sv` memakai model keypad dengan pantulan kontak, membandingkan setiap vektor dengan DUT, memeriksa tepat satu `key_valid` per tekanan dengan kode yang benar, dan mencatat coverage state/transisi.

Hasil saat ini:
- `sha256_core`: 44 vektor, 221 pemeriksaan lulus (digest, 129 siklus, pulsa done, start saat busy diabaikan).
- `pin_lock_core` dengan SHA-256: 574 vektor, 3357 pemeriksaan lulus; coverage 8/8 state, 15/15 transisi, 4/4 state scanner.
- `pin_lock_core` tanpa SHA-256: hasil sama, PASS.
- Uji mutasi: batas `tries_last` diubah → 290 kegagalan; satu konstanta K SHA-256 diubah 1 bit → FAIL. Testbench memang menangkap kesalahan.

## 9. Ruang lingkup

Wajib (core): semua fungsi di atas, demo FPGA, GDS Sky130 DRC 0 dan LVS clean.
Nice-to-have: perbandingan Sky130 vs GF180MCU, scan chain / fault coverage (DFT), wrapper yang memilih vendor otomatis, tampilan hitung mundur lockout.
