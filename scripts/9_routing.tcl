# -----------------------------------------------------------------------------
# Stage: Routing
# Tool: OpenROAD (TritonRoute)
# Description: Routes physical metal wires to connect all standard cells 
#              according to the netlist.
# -----------------------------------------------------------------------------

# Load state
read_lef $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/techlef/sky130_fd_sc_hd__nom.tlef
read_lef $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef
read_def cts_out.def
read_liberty $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__tt_025C_1v80.lib
read_sdc ../sdc/code_converter.sdc

# 1. Global Routing (FastRoute)
# Creates a rough routing guide and identifies bottlenecks/congestion
global_route \
    -guide_file route_guide.txt \
    -congestion_iterations 50 \
    -allow_congestion

# 2. Detailed Routing (TritonRoute)
# Performs the actual physical pin-to-pin wiring following the global route guide
detailed_route \
    -output_drc drc.rpt \
    -output_guide route_guide.txt \
    -bottom_routing_layer met1 \
    -top_routing_layer met5 \
    -verbose 1

# Extract parasitics (Resistance and Capacitance of the routed wires)
extract_parasitics -ext_model_file $::env(PDK_ROOT)/sky130A/libs.tech/openroad/rcx_patterns.rules
write_spef routed.spef

# Write the final physical DEF
write_def routed_out.def
# Write the structural Verilog netlist reflecting all physical modifications
write_verilog routed_netlist.v

puts "Routing Completed."
