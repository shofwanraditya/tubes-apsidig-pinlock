###############################################################################
# Created by write_sdc
###############################################################################
current_design pin_lock_core
###############################################################################
# Timing Constraints
###############################################################################
create_clock -name clk -period 25.0000 [get_ports {clk}]
set_clock_transition 0.1500 [get_clocks {clk}]
set_clock_uncertainty 0.2500 clk
set_propagated_clock [get_clocks {clk}]
set_input_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {kp_col_n[0]}]
set_input_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {kp_col_n[1]}]
set_input_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {kp_col_n[2]}]
set_input_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {kp_col_n[3]}]
set_input_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {rst_n}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {alarm}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {entry_cnt[0]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {entry_cnt[1]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {entry_cnt[2]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {error}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {key_code[0]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {key_code[1]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {key_code[2]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {key_code[3]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {key_valid}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {kp_row_n[0]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {kp_row_n[1]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {kp_row_n[2]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {kp_row_n[3]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {state[0]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {state[1]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {state[2]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {tries[0]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {tries[1]}]
set_output_delay 5.0000 -clock [get_clocks {clk}] -add_delay [get_ports {unlock}]
###############################################################################
# Environment
###############################################################################
set_load -pin_load 0.0334 [get_ports {alarm}]
set_load -pin_load 0.0334 [get_ports {error}]
set_load -pin_load 0.0334 [get_ports {key_valid}]
set_load -pin_load 0.0334 [get_ports {unlock}]
set_load -pin_load 0.0334 [get_ports {entry_cnt[2]}]
set_load -pin_load 0.0334 [get_ports {entry_cnt[1]}]
set_load -pin_load 0.0334 [get_ports {entry_cnt[0]}]
set_load -pin_load 0.0334 [get_ports {key_code[3]}]
set_load -pin_load 0.0334 [get_ports {key_code[2]}]
set_load -pin_load 0.0334 [get_ports {key_code[1]}]
set_load -pin_load 0.0334 [get_ports {key_code[0]}]
set_load -pin_load 0.0334 [get_ports {kp_row_n[3]}]
set_load -pin_load 0.0334 [get_ports {kp_row_n[2]}]
set_load -pin_load 0.0334 [get_ports {kp_row_n[1]}]
set_load -pin_load 0.0334 [get_ports {kp_row_n[0]}]
set_load -pin_load 0.0334 [get_ports {state[2]}]
set_load -pin_load 0.0334 [get_ports {state[1]}]
set_load -pin_load 0.0334 [get_ports {state[0]}]
set_load -pin_load 0.0334 [get_ports {tries[1]}]
set_load -pin_load 0.0334 [get_ports {tries[0]}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {clk}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {rst_n}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {kp_col_n[3]}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {kp_col_n[2]}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {kp_col_n[1]}]
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin {Y} -input_transition_rise 0.0000 -input_transition_fall 0.0000 [get_ports {kp_col_n[0]}]
set_timing_derate -early 0.9500
set_timing_derate -late 1.0500
###############################################################################
# Design Rules
###############################################################################
set_max_transition 0.7500 [current_design]
set_max_capacitance 0.2000 [current_design]
set_max_fanout 10.0000 [current_design]
