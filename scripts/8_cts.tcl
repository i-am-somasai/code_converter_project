# -----------------------------------------------------------------------------
# Stage: Clock Tree Synthesis (CTS)
# Tool: OpenROAD (TritonCTS)
# Description: Builds a balanced H-tree routing topology to deliver the clock 
#              signal to all sequential elements with minimum skew.
# -----------------------------------------------------------------------------

# Load initial state
read_lef $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/techlef/sky130_fd_sc_hd__nom.tlef
read_lef $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef
read_def placed_out.def
read_liberty $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__tt_025C_1v80.lib
read_sdc ../sdc/code_converter.sdc

# Define defining buffers/inverters used to build the tree
configure_cts_characterization \
    -sqr_cap 0.0001 \
    -sqr_res 0.0001 \
    -max_slew 1.5

# Run TritonCTS
clock_tree_synthesis \
    -buf_list "sky130_fd_sc_hd__clkbuf_1 sky130_fd_sc_hd__clkbuf_2 sky130_fd_sc_hd__clkbuf_4" \
    -root_buf "sky130_fd_sc_hd__clkbuf_4" \
    -sink_clustering_enable \
    -sink_clustering_size 10 \
    -distance_between_buffers 50

# Because CTS inserts new buffers, we must re-legalize placement
detailed_placement

# Write CTS output
write_def cts_out.def
puts "Clock Tree Synthesis completed."
