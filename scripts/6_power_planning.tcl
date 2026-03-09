# -----------------------------------------------------------------------------
# Stage: Power Planning (PDN - Power Delivery Network)
# Tool: OpenROAD
# Description: Creates the grid of VDD and VSS power lines across the chip.
# -----------------------------------------------------------------------------

# Read the physical design from previous stage
read_lef $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/techlef/sky130_fd_sc_hd__nom.tlef
read_lef $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef
read_def floorplan_out.def

# Configure the PDN grid
# Standard cells need VDD/VSS (VPWR/VGND in sky130) connected to the core rings/stripes
pdngen \
    -vdd_nets "VPWR" \
    -vss_nets "VGND" \
    -stdcell_vdd "VPWR" \
    -stdcell_vss "VGND" \
    -halo "2.0" \
    -grid_stdcell_pitch "5.44" \
    -grid_stdcell_width "0.48" \
    -grid_macro_pitch "10" \
    -grid_macro_width "1" \
    -tech_file $::env(PDK_ROOT)/sky130A/libs.tech/openlane/rules.openroad

# Write out the updated DEF file with Power grid inserted
write_def pdn_out.def
puts "Power Planning completed."
