# Panduan Prototipe FPGA DE1-SoC

## 1. Sambungan keypad dan aktuator ke header GPIO_0 (JP1)

Pada header 40 pin Terasic, pin header nomor n+1 adalah `GPIO_0[n]` untuk n = 0..9, pin 11 = 5 V, pin 12 = GND, pin 29 = 3,3 V, pin 30 = GND. Cocokkan lagi dengan gambar header di DE1-SoC User Manual sebelum menyambung.

| Sinyal | GPIO | Pin FPGA | Pin header | Ke |
|---|---|---|---|---|
| Baris R1 (1 2 3 A) | `GPIO_0[0]` | AC18 | 1 | keypad R1 |
| Baris R2 (4 5 6 B) | `GPIO_0[1]` | Y17 | 2 | keypad R2 |
| Baris R3 (7 8 9 C) | `GPIO_0[2]` | AD17 | 3 | keypad R3 |
| Baris R4 (* 0 # D) | `GPIO_0[3]` | Y18 | 4 | keypad R4 |
| Kolom C1 | `GPIO_0[4]` | AK16 | 5 | keypad C1 |
| Kolom C2 | `GPIO_0[5]` | AK18 | 6 | keypad C2 |
| Kolom C3 | `GPIO_0[6]` | AK19 | 7 | keypad C3 |
| Kolom C4 | `GPIO_0[7]` | AJ19 | 8 | keypad C4 |
| Relay / solenoid | `GPIO_0[8]` | AJ17 | 9 | IN modul relay |
| Buzzer | `GPIO_0[9]` | AJ16 | 10 | IN modul buzzer |

Catatan:
- Urutan 8 pin keypad membran umumnya R1 R2 R3 R4 C1 C2 C3 C4 dari kiri, tetapi tidak semua produk sama. Cek dengan multimeter: tekan satu tombol dan cari dua pin yang tersambung.
- Kolom memakai pull-up internal FPGA (`WEAK_PULL_UP_RESISTOR` di `.qsf`). Bila pembacaan tidak stabil, tambahkan resistor 10 kΩ ke 3,3 V pada tiap kolom.
- GPIO hanya 3,3 V dan arusnya kecil. Pakai modul relay yang punya transistor driver (input 3,3 V) dan catu solenoid terpisah; jangan menyambung kumparan relay langsung ke GPIO.
- Tanpa keypad pun demo tetap bisa dilihat di LED dan HEX, tetapi input harus dari keypad.

## 2. Kompilasi di Quartus

1. Buka `fpga/de1soc/pin_lock.qpf` (Quartus Prime Lite).
2. Processing > Start Compilation.
3. Tools > Programmer, pilih `output_files/pin_lock.sof`, Start.

## 3. Yang dilaporkan untuk rubrik FPGA

| Data | Tempat di Quartus |
|---|---|
| ALM, register, pin | Compilation Report > Fitter > Resource Usage Summary |
| Fmax | Compilation Report > Timing Analyzer > Slow 1100mV 85C Model > Fmax Summary |
| Slack setup/hold | Timing Analyzer > Setup/Hold Summary (target 20 ns) |
| Resource per modul | Fitter > Resource Utilization by Entity (core vs wrapper) |

Pisahkan angka `u_core` dan wrapper (logika HEX dan LED) dari tabel per-entity, karena yang dibandingkan dengan ASIC adalah core saja.

## 4. Skenario demo live

| Langkah | Tekan | Tampilan HEX | LED |
|---|---|---|---|
| Setelah reset | | `P ____` | LEDR[6:4] = 000 |
| Isi PIN | 1 2 3 4 | `P ----` | LEDR[3] berkedip tiap tombol |
| Buka | # | `OPEn` | LEDR[0] menyala 5 s, relay aktif |
| PIN salah | 1 1 1 1 # | `Err  1` | LEDR[1] 1,5 s |
| Salah 3 kali | (ulang) | `LOC` | LEDR[2] 30 s, buzzer |
| Ganti PIN | 1234 # A 5 6 7 8 # | `S ----` lalu `P ____` | |
| PIN baru | 5 6 7 8 # | `OPEn` | |

Rekam video demo dan simpan di `fpga/` sesuai ketentuan repo.
