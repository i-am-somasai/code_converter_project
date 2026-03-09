# -----------------------------------------------------------------------------
# Stage: Placement
# Tool: OpenROAD
# Description: Places all standard cells in the core area optimally to minimize wirelength.
# -----------------------------------------------------------------------------

# Read definitions and previous DEF
read_lef $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/techlef/sky130_fd_sc_hd__nom.tlef
read_lef $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef
read_def pdn_out.def

# Read technology libraries for delay modelling during placement
read_liberty $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__tt_025C_1v80.lib

# Read Timing Constraints (SDC)
read_sdc ../sdc/code_converter.sdc

# 1. Global Placement
# Roughly places cells to minimize wirelength and congestion.
global_placement -density 0.55 -pad_left 2 -pad_right 2

# 2. Resizer (Optimize Design)
# Fix max slew, max capacitance, and max fanout violations by resizing cells or inserting buffers
estimate_parasitics -placement
repair_design -max_wire_length 500
repair_tie_fanout -separation 10

# 3. Detailed Placement
# Legalizes the global placement, snapping cells strictly to the floorplan rows and preventing overlaps.
detailed_placement

# Write out the placed DEF
write_def placed_out.def
puts "Placement completed."
