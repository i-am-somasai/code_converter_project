# -----------------------------------------------------------------------------
# Stage: GDSII Generation (Tape-out)
# Tool: Magic
# Description: Converts the structural DEF layout into the binary GDSII format
#              which is sent directly to the semiconductor foundry for fabrication.
# -----------------------------------------------------------------------------

# Start Magic in batch mode
# Usage: magic -dnull -noconsole -rcfile $PDK_ROOT/sky130A/libs.tech/magic/sky130A.magicrc 13_gds_generation.tcl

# Read the technology LEFs
lef read $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/techlef/sky130_fd_sc_hd__nom.tlef
lef read $::env(PDK_ROOT)/sky130A/libs.ref/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef

# Read the physical DEF that was completely routed
def read routed_out.def

# Flatten the layout if necessary and map cell names
load code_converter
select top cell

# Configure GDS Generation Properties
cif istyle sky130(vendor)
cif ostyle sky130()
gds compress false
gds readonly true
gds rescale false

# Write out the final tape-out file
puts "Streaming out GDSII..."
gds write code_converter.gds

# Extract SPICE for LVS (if not done previously)
extract do local
extract all
ext2spice lvs
ext2spice -o code_converter_extracted.spice code_converter.ext

puts "GDSII Generation completed! 'code_converter.gds' is ready for the foundry."
quit
