# Simulasi QuestaSim. Dari console Questa: cd <folder>/sim lalu: do run_tb.do
# Jalankan golden model Python lebih dulu bila vektor belum ada.
# Varian tanpa SHA: ganti baris vsim dengan  vsim -gUSE_SHA256=0 ...
if {[file exists work]} {vdel -lib work -all}
vlib work
vlog -sv ../src/sha256_core.sv ../src/tick_gen.sv ../src/keypad_scanner.sv ../src/pin_lock_ctrl.sv ../src/pin_lock_datapath.sv ../src/pin_lock_core.sv
vlog -sv ../tb/pin_lock_core_tb.sv
vsim -voptargs=+acc work.pin_lock_core_tb

# Nama sinyal pendek (tanpa path hierarki)
config wave -signalnamewidth 1

add wave -divider "Keypad"
add wave sim:/pin_lock_core_tb/dut/kp_row_n
add wave sim:/pin_lock_core_tb/dut/kp_col_n
add wave sim:/pin_lock_core_tb/dut/u_scan/state_q
add wave sim:/pin_lock_core_tb/dut/key_valid
add wave -radix unsigned sim:/pin_lock_core_tb/dut/key_code
add wave -divider "FSM"
add wave sim:/pin_lock_core_tb/dut/u_ctrl/state_q
add wave -radix unsigned sim:/pin_lock_core_tb/dut/entry_cnt
add wave -radix hex sim:/pin_lock_core_tb/dut/u_dp/entry_q
add wave sim:/pin_lock_core_tb/dut/u_ctrl/hash_start
add wave sim:/pin_lock_core_tb/dut/u_ctrl/hash_done
add wave -radix hex sim:/pin_lock_core_tb/dut/u_dp/g_sha/digest
add wave -radix hex sim:/pin_lock_core_tb/dut/u_dp/g_sha/hash_q
add wave -radix unsigned sim:/pin_lock_core_tb/dut/tries
add wave -radix unsigned sim:/pin_lock_core_tb/dut/u_dp/tmr_q
add wave -divider "Keluaran"
add wave sim:/pin_lock_core_tb/dut/unlock
add wave sim:/pin_lock_core_tb/dut/error
add wave sim:/pin_lock_core_tb/dut/alarm
run -all

# Perbesar ke pengisian PIN 1234# pertama sampai pintu terbuka (150 - 380 ms).
# Untuk melihat detail ENTRY -> HASH -> CHECK -> UNLOCKED saat tombol #:
#   wave zoom range 361000us 366000us
wave zoom range 150ms 380ms
