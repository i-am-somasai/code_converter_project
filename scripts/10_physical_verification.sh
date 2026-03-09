#!/bin/bash
# -----------------------------------------------------------------------------
# Stage: Physical Verification (DRC & LVS)
# Tools: Magic (DRC) and Netgen (LVS)
# Description: Checks the physical layout against the foundry's Design Rules (DRC)
#              and verifies the Layout matches the original Schematic (LVS).
# -----------------------------------------------------------------------------

echo "Starting Physical Verification..."

export PDK_ROOT=${PDK_ROOT:-/openlane/pdks}

# 1. DRC (Design Rule Check) using Magic
# Magic reads the DEF and LEF and checks for width, spacing, and via enclosure rules
cat << EOF > run_drc.tcl
drc on
ext2spice lvs
drc check
drc catchup
drc count
quit
EOF

echo "Running Magic DRC..."
magic -dnull -noconsole -rcfile $PDK_ROOT/sky130A/libs.tech/magic/sky130A.magicrc run_drc.tcl > drc_report.log
echo "DRC Complete. Check drc_report.log"

# 2. LVS (Layout vs Schematic) using Netgen
# Compares the gate-level synthesized netlist against the extracted spice netlist from layout
cat << EOF > setup_netgen.tcl
lvs {extracted_layout.spice code_converter} {../synth_netlist.v code_converter} $PDK_ROOT/sky130A/libs.tech/netgen/sky130A_setup.tcl lvs_report.out
quit
EOF

echo "Running Netgen LVS..."
netgen -batch source setup_netgen.tcl
echo "LVS Complete. Check lvs_report.out"
