# -----------------------------------------------------------------------------
# Stage: Floorplanning
# Tool: OpenROAD
# Description: Initializes the core area, die area, and places IO pins.
# -----------------------------------------------------------------------------

# Read the technology LEF (Library Exchange Format)
read_lef $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/techlef/sky130_fd_sc_hd__nom.tlef
# Read the macro LEFs
read_lef $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef

# Read the synthesized gate-level netlist
read_verilog synth_netlist.v
link_design Code_Converter

# Initialize floorplan
# -die_area: X0 Y0 X1 Y1 (Dimensions in microns)
# -core_area: X0 Y0 X1 Y1 (Internal core area where standard cells sit)
initialize_floorplan \
    -die_area "0 0 100 100" \
    -core_area "5 5 95 95" \
    -site unithd

# Place IO Pins along the boundaries
place_pins -random -hor_layers met3 -ver_layers met2

# Add Endcap and Tap cells (required to prevent latch-up in bulk CMOS)
tapcell \
    -endcap_cpp 2 \
    -distance 13 \
    -tapcell_master "sky130_fd_sc_hd__tapvpwrvgnd_1" \
    -endcap_master "sky130_fd_sc_hd__decap_3"

# Write out the floorplanned Design Exchange Format (DEF) file
write_def floorplan_out.def
puts "Floorplanning completed."
