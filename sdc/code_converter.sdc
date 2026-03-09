# Create a generic basic clock constraint of 100MHz (10.0ns)
create_clock [get_ports clk] -name core_clock -period 10.0

# Set uncertainty (jitter) to 10% of clock period
set_clock_uncertainty 1.0 [get_clocks core_clock]

# Set transition time for the clock
set_clock_transition 0.5 [get_clocks core_clock]

# Set input/output delays relative to the clock
# Assume 20% of the clock period for external devices
set_input_delay -max 2.0 -clock [get_clocks core_clock] [all_inputs_except_clock]
set_input_delay -min 0.5 -clock [get_clocks core_clock] [all_inputs_except_clock]

set_output_delay -max 2.0 -clock [get_clocks core_clock] [all_outputs]
set_output_delay -min 0.5 -clock [get_clocks core_clock] [all_outputs]

# Set a reasonable driving cell and load capping
set_driving_cell -lib_cell sky130_fd_sc_hd__inv_2 -pin Y [all_inputs_except_clock]
set_load 0.05 [all_outputs]

# Define max transition and capacitance to restrict the tool synthesis
set_max_transition 1.5 [current_design]
set_max_capacitance 0.5 [current_design]
