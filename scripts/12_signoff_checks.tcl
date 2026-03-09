# -----------------------------------------------------------------------------
# Stage: Signoff Checks & Reporting
# Tool: OpenROAD / Misc Python scripts in OpenLane
# Description: Generating final area, power, and manufacturability metrics.
# -----------------------------------------------------------------------------

# Read the final routed design
read_lef $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/techlef/sky130_fd_sc_hd__nom.tlef
read_lef $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef
read_def routed_out.def
read_liberty $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__tt_025C_1v80.lib
read_sdc ../sdc/code_converter.sdc
read_spef routed.spef

# 1. Report Final Physical Area and Core Utilization
report_design_area > signoff_area.rpt

# 2. Report Power Consumption (Dynamic and Leakage)
# Assumes default switching activity if VCD isn't provided
report_power -corner default > signoff_power.rpt

# 3. Floating Net and Unrouted Net Check
report_floating_nets > signoff_floating_nets.rpt

# 4. Antenna Violation Checks
# Checks if long metal wires during fabrication will collect enough charge to destroy the transistor gates
check_antennas -report_file signoff_antenna.rpt

puts "Signoff Checks Completed. Design is ready for Tape-out if reports are clean."
