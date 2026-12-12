#!/bin/sh
# Lint Verilator untuk core (harus bersih tanpa warning). Jalankan dari sim/.
set -e
SRC="../src/sha256_core.sv ../src/tick_gen.sv ../src/keypad_scanner.sv \
     ../src/pin_lock_ctrl.sv ../src/pin_lock_datapath.sv ../src/pin_lock_core.sv"
verilator --lint-only -Wall --top-module pin_lock_core $SRC
echo "LINT USE_SHA256=1: bersih"
verilator --lint-only -Wall "-GUSE_SHA256=1'b0" --top-module pin_lock_core $SRC
echo "LINT USE_SHA256=0: bersih"
