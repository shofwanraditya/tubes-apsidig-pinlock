# Simulasi QuestaSim sha256_core. Dari console Questa: cd <folder>/sim lalu: do run_sha256.do
if {[file exists work]} {vdel -lib work -all}
vlib work
vlog -sv ../src/sha256_core.sv ../tb/sha256_core_tb.sv
vsim -voptargs=+acc work.sha256_core_tb

# Nama sinyal pendek (tanpa path hierarki)
config wave -signalnamewidth 1

add wave -divider "Kendali"
add wave sim:/sha256_core_tb/dut/clk
add wave sim:/sha256_core_tb/dut/start
add wave sim:/sha256_core_tb/dut/busy
add wave sim:/sha256_core_tb/dut/done
add wave -radix unsigned sim:/sha256_core_tb/dut/rnd_q
add wave sim:/sha256_core_tb/dut/phase_q
add wave sim:/sha256_core_tb/dut/fin_q
add wave -divider "Data"
add wave -radix hex sim:/sha256_core_tb/dut/block
add wave -radix hex sim:/sha256_core_tb/dut/w_q
add wave -radix hex sim:/sha256_core_tb/dut/a_q
add wave -radix hex sim:/sha256_core_tb/dut/e_q
add wave -radix hex sim:/sha256_core_tb/dut/digest
run -all

# Perbesar ke vektor ke-2: hash "abc" (contoh FIPS 180-4), 2,7 us - 5,4 us
# digest akhir harus ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
wave zoom range 2700ns 5400ns
