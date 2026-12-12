#!/bin/sh
# Simulasi dengan Icarus Verilog. Jalankan dari folder sim/:  sh run_iverilog.sh
set -e
cd ../tb/golden
python3 sha256_vectors.py --out ../vectors/sha256_vectors.txt
python3 pin_lock_model.py --out ../vectors/pin_lock_vectors.txt
cd ../../sim
echo "== 1. sha256_core =="
iverilog -g2012 -o sha256_core_tb.vvp ../src/sha256_core.sv ../tb/sha256_core_tb.sv
vvp -n sha256_core_tb.vvp
echo "== 2. pin_lock_core, PIN disimpan sebagai hash SHA-256 =="
iverilog -g2012 -o pin_lock_core_tb.vvp ../src/*.sv ../tb/pin_lock_core_tb.sv
vvp -n pin_lock_core_tb.vvp
echo "== 3. pin_lock_core, PIN disimpan langsung (pembanding) =="
iverilog -g2012 -Ppin_lock_core_tb.USE_SHA256=0 -o pin_lock_core_plain_tb.vvp ../src/*.sv ../tb/pin_lock_core_tb.sv
vvp -n pin_lock_core_plain_tb.vvp +nodump
echo "Waveform: gtkwave pin_lock_core_tb.vcd / sha256_core_tb.vcd"
