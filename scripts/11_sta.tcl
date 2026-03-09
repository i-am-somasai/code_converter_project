# -----------------------------------------------------------------------------
# Stage: Static Timing Analysis (STA)
# Tool: OpenSTA
# Description: Performs signoff timing checks (Setup, Hold, Max Slew, Max Cap)
#              on the fully routed design with extracted RC parasitics.
# -----------------------------------------------------------------------------

# Read the structural Verilog netlist produced after routing
read_verilog routed_netlist.v

# Read technology libraries (Multi-Corner Multi-Mode - MCMM typically done here)
# For simplicity we read the typical corner
read_liberty $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__tt_025C_1v80.lib

# Read original timing constraints
read_sdc ../sdc/code_converter.sdc

# Load the exact wire RC delays extracted from the routing stage
read_spef routed.spef

# Perform Setup Time Analysis
puts "=================== SETUP ANALYSIS ==================="
report_checks -path_delay min_max -fields {slew cap input nets dir} -format full_clock_expanded -group_count 50 -endpoint_count 5 > setup_timing.rpt

# Perform Hold Time Analysis
puts "=================== HOLD ANALYSIS ==================="
report_checks -path_delay min -fields {slew cap input nets dir} -format full_clock_expanded -group_count 50 -endpoint_count 5 > hold_timing.rpt

# Report global violations (Slew, Capacitance, Fanout)
puts "=================== DESIGN VIOLATIONS ==================="
report_check_types -max_slew -max_capacitance -max_fanout -violators > violations.rpt

puts "Static Timing Analysis complete! Check timing reports."
