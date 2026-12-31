# OpenROAD Place-and-Route Flow Script for Code_Converter on SKY130
# Usage (from repository root): openroad -no_splash -exit flow/openroad_flow.tcl

set DESIGN_NAME "Code_Converter"
set SYNTH_NETLIST "build/synth_netlist.v"
set SDC_FILE "sdc/code_converter.sdc"
set OUT_DIR "build/openroad"
set RPT_DIR "reports"
set_thread_count 4

proc resolve_sky130_pdk {} {
    if {[info exists ::env(PDK_ROOT)] && $::env(PDK_ROOT) ne ""} {
        set cand "$::env(PDK_ROOT)/sky130A"
        if {[file isdirectory $cand]} { return $cand }
        if {[file isdirectory $::env(PDK_ROOT)]} { return $::env(PDK_ROOT) }
    }
    set volare_dirs [glob -nocomplain "$::env(HOME)/.volare/volare/sky130/versions/*/sky130A"]
    if {[llength $volare_dirs] > 0} {
        return [lindex [lsort $volare_dirs] end]
    }
    set ciel_dirs [glob -nocomplain "$::env(HOME)/.ciel/ciel/sky130/versions/*/sky130A"]
    if {[llength $ciel_dirs] > 0} {
        return [lindex [lsort $ciel_dirs] end]
    }
    if {[file isdirectory "/usr/share/pdk/sky130A"]} {
        return "/usr/share/pdk/sky130A"
    }
    return ""
}

puts "=== STAGE 0: Read PDK, Netlist & SDC ==="
set pdk_dir [resolve_sky130_pdk]
set tech_lef "$pdk_dir/libs.ref/sky130_fd_sc_hd/techlef/sky130_fd_sc_hd__nom.tlef"
set cell_lef "$pdk_dir/libs.ref/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef"
set lib_dir "$pdk_dir/libs.ref/sky130_fd_sc_hd/lib"
array set corner_libs {
    tt sky130_fd_sc_hd__tt_025C_1v80.lib
    ss sky130_fd_sc_hd__ss_100C_1v60.lib
    ff sky130_fd_sc_hd__ff_n40C_1v95.lib
}
set run_corners {tt ss ff}
set lib_file "$lib_dir/$corner_libs(tt)"
set rcx_rules "$pdk_dir/libs.tech/openlane/rules.openrcx.sky130A.nom.magic"

if {$pdk_dir eq "" || ![file exists $tech_lef] || ![file exists $cell_lef] || ![file exists $lib_file]} {
    puts stderr "ERROR: SKY130 PDK LEF/LIB files not found. Set PDK_ROOT or install sky130A via volare."
    exit 1
}
if {![file exists $SYNTH_NETLIST]} {
    puts stderr "ERROR: $SYNTH_NETLIST not found. Run 'make synth' first."
    exit 1
}

file mkdir $OUT_DIR $RPT_DIR

read_lef $tech_lef
read_lef $cell_lef
define_corners {*}$run_corners
foreach cname $run_corners {
    set cpath "$lib_dir/$corner_libs($cname)"
    if {![file exists $cpath]} {
        puts stderr "ERROR: Missing liberty file for corner $cname: $cpath"
        exit 1
    }
    read_liberty -corner $cname $cpath
}
read_verilog $SYNTH_NETLIST
link_design $DESIGN_NAME

# Stage 0 port check: fail immediately if any top-level port was severed during import.
set _block [ord::get_db_block]
set _disc 0
set _ports 0
set _pfh [open "$RPT_DIR/openroad_port_check.txt" w]
foreach _bt [$_block getBTerms] {
    incr _ports
    set _net [$_bt getNet]
    if {$_net eq "NULL" || [llength [$_net getITerms]] == 0} {
        puts stderr "ERROR: Disconnected top-level port: [$_bt getName]"
        puts $_pfh "DISCONNECTED: [$_bt getName]"
        incr _disc
    }
}
puts "Top-level port check: $_ports ports, $_disc disconnected."
puts $_pfh "Top-level ports: $_ports"
puts $_pfh "Disconnected top-level ports: $_disc"
close $_pfh
if {$_disc > 0} {
    exit 1
}

read_sdc $SDC_FILE

set drc_excl_file "$pdk_dir/libs.tech/openlane/sky130_fd_sc_hd/drc_exclude.cells"
if {[file exists $drc_excl_file]} {
    set fh [open $drc_excl_file r]
    set excl_list {}
    while {[gets $fh line] >= 0} {
        set line [string trim $line]
        if {$line ne "" && ![string match "#*" $line]} {
            lappend excl_list "sky130_fd_sc_hd__*/$line"
            lappend excl_list $line
        }
    }
    close $fh
    set_dont_use [get_lib_cells -quiet $excl_list]
    puts "Marked DRC-excluded SKY130 cells dont_use."
}
set_dont_use [get_lib_cells -quiet *probe*]
puts "STAGE 0 PASS: Design linked and constrained."

puts "=== STAGE 1: Floorplan & Tracks ==="
# 164 SKY130 cells (1487.68 um^2). At 45% utilization + 10 um core margin,
# the core is ~58x58 um (die ~78x78 um), large enough for clean PDN stripes,
# tap cells, and IO pin routing with ample congestion margin.
initialize_floorplan -utilization 45 -aspect_ratio 1.0 -core_space 10 -site unithd
make_tracks li1  -x_offset 0.23 -x_pitch 0.46 -y_offset 0.17 -y_pitch 0.34
make_tracks met1 -x_offset 0.17 -x_pitch 0.34 -y_offset 0.17 -y_pitch 0.34
make_tracks met2 -x_offset 0.23 -x_pitch 0.46 -y_offset 0.23 -y_pitch 0.46
make_tracks met3 -x_offset 0.34 -x_pitch 0.68 -y_offset 0.34 -y_pitch 0.68
make_tracks met4 -x_offset 0.46 -x_pitch 0.92 -y_offset 0.46 -y_pitch 0.92
make_tracks met5 -x_offset 1.70 -x_pitch 3.40 -y_offset 1.70 -y_pitch 3.40
report_design_area
puts "STAGE 1 PASS: Floorplan initialized."

puts "=== STAGE 2: Pin Placement ==="
place_pins -hor_layers met3 -ver_layers met2
puts "STAGE 2 PASS: Pins placed."

puts "=== STAGE 3: Tap Cells & Endcaps ==="
tapcell -tapcell_master sky130_fd_sc_hd__tapvpwrvgnd_1 \
        -endcap_master sky130_fd_sc_hd__decap_3 \
        -distance 13
puts "STAGE 3 PASS: Tap cells inserted."

puts "=== STAGE 4: Power Delivery Network (PDN) ==="
add_global_connection -net VDD -inst_pattern .* -pin_pattern {^VPWR$} -power
add_global_connection -net VDD -inst_pattern .* -pin_pattern {^VPB$} -power
add_global_connection -net VSS -inst_pattern .* -pin_pattern {^VGND$} -ground
add_global_connection -net VSS -inst_pattern .* -pin_pattern {^VNB$} -ground
global_connect
set_voltage_domain -name CORE -power VDD -ground VSS
define_pdn_grid -name stdcell_grid -voltage_domains CORE
add_pdn_stripe -grid stdcell_grid -layer met1 -width 0.48 -followpins
add_pdn_stripe -grid stdcell_grid -layer met4 -width 1.60 -pitch 25.0 -offset 13.0
add_pdn_stripe -grid stdcell_grid -layer met5 -width 1.60 -pitch 25.0 -offset 13.0
add_pdn_connect -grid stdcell_grid -layers {met1 met4}
add_pdn_connect -grid stdcell_grid -layers {met4 met5}
pdngen
puts "STAGE 4 PASS: PDN generated."

puts "=== STAGE 5: Tie Cells, Design Repair & Global/Detailed Placement ==="
insert_tiecells sky130_fd_sc_hd__conb_1/HI -prefix "TIE_HI_"
insert_tiecells sky130_fd_sc_hd__conb_1/LO -prefix "TIE_LO_"
set_wire_rc -signal -layer met2
set_wire_rc -clock -layer met3
estimate_parasitics -placement
repair_design
global_placement -density 0.60 -routability_driven -timing_driven
detailed_placement
check_placement -verbose
estimate_parasitics -placement
puts "Post-Placement Area/Timing:"
report_design_area
report_wns
report_worst_slack -min
puts "STAGE 5 PASS: Placement complete."

puts "=== STAGE 6: Clock Tree Synthesis (CTS) & Post-CTS Repair ==="
repair_clock_inverters
clock_tree_synthesis -root_buf sky130_fd_sc_hd__clkbuf_4 \
                     -buf_list {sky130_fd_sc_hd__clkbuf_1 sky130_fd_sc_hd__clkbuf_2 sky130_fd_sc_hd__clkbuf_4 sky130_fd_sc_hd__clkbuf_8} \
                     -sink_clustering_enable
set_propagated_clock [all_clocks]
repair_clock_nets
detailed_placement
estimate_parasitics -placement
repair_timing -setup -hold -hold_margin 0.0 -verbose
detailed_placement
estimate_parasitics -placement
puts "Post-CTS Area/Timing:"
report_design_area
report_wns
report_worst_slack -min
puts "STAGE 6 PASS: CTS and timing repair complete."

puts "=== STAGE 7: Global & Detailed Routing ==="
# Route signals and clock on met1-met3 so TritonRoute does not emit short
# 0.23 um M2M3_PR -> M3M4_PR met3 via-hops (< 0.24 um^2 Magic met3.6 min-area).
# PDN power stripes remain on met1/met4/met5 with wide met3 landing pads.
set_routing_layers -signal met1-met3 -clock met1-met3
global_route -congestion_iterations 50 -verbose
estimate_parasitics -global_routing
puts "Post-Global-Route Timing:"
report_wns
report_worst_slack -min

detailed_route -bottom_routing_layer met1 -top_routing_layer met3 -droute_end_iter 15 -clean_patches -output_drc "$RPT_DIR/openroad_drc.rpt" -verbose 1
puts "STAGE 7 PASS: Detailed routing complete."

puts "=== STAGE 8: Parasitic Extraction & Final Post-Route STA ==="
puts "--- Parasitic annotation BEFORE extract_parasitics ---"
report_parasitic_annotation -report_unannotated > "$RPT_DIR/openroad_parasitics_before.rpt"
report_parasitic_annotation

if {[file exists $rcx_rules]} {
    define_process_corner -ext_model_index 0 X
    extract_parasitics -ext_model_file $rcx_rules
} else {
    extract_parasitics -lef_res
}
write_spef "$OUT_DIR/route.spef"

puts "--- Parasitic annotation AFTER extract_parasitics ---"
report_parasitic_annotation -report_unannotated > "$RPT_DIR/openroad_parasitics_after.rpt"
report_parasitic_annotation

# Check antennas and floating nets
check_antennas -report_file "$RPT_DIR/openroad_antenna.rpt"
report_floating_nets > "$RPT_DIR/openroad_floating_nets.rpt"

# Save typical-corner timing reports from the flow itself (for cross-check vs sta_corners.tcl)
report_design_area
report_wns > "$RPT_DIR/openroad_wns.rpt"
report_tns > "$RPT_DIR/openroad_tns.rpt"
report_worst_slack -max > "$RPT_DIR/openroad_wns_slack.rpt"
report_worst_slack -min > "$RPT_DIR/openroad_whs.rpt"
report_checks -corner tt -path_delay max -format full_clock_expanded -digits 3 > "$RPT_DIR/openroad_setup.rpt"
report_checks -corner tt -path_delay min -format full_clock_expanded -digits 3 > "$RPT_DIR/openroad_hold.rpt"
report_power -corner tt > "$RPT_DIR/openroad_power.rpt"
write_db "$OUT_DIR/route_pre_fill.odb"

puts "=== STAGE 8b: Filler Placement & Final Exports ==="
filler_placement {sky130_fd_sc_hd__fill_8 sky130_fd_sc_hd__fill_4 sky130_fd_sc_hd__fill_2 sky130_fd_sc_hd__fill_1} -prefix FILLER_
global_connect
puts "Post-Filler Area:"
report_design_area
report_design_area

# Count standard cells, taps/endcaps, tie cells, and filler cells
set _insts [$_block getInsts]
set _n_total [llength $_insts]
set _n_fill 0
set _n_tap 0
set _n_decap 0
set _n_tie 0
set _n_clkbuf 0
foreach _inst $_insts {
    set _m [[$_inst getMaster] getName]
    if {[string match "*__fill_*" $_m]} { incr _n_fill } \
    elseif {[string match "*__tapvpwrvgnd_*" $_m]} { incr _n_tap } \
    elseif {[string match "*__decap_*" $_m]} { incr _n_decap } \
    elseif {[string match "*__conb_*" $_m]} { incr _n_tie } \
    elseif {[string match "*__clkbuf_*" $_m]} { incr _n_clkbuf }
}
set _n_logic [expr {$_n_total - $_n_fill - $_n_tap - $_n_decap - $_n_tie - $_n_clkbuf}]
set _cfh [open "$RPT_DIR/openroad_cell_counts.txt" w]
puts $_cfh "Total instances: $_n_total"
puts $_cfh "Logic + FF cells: $_n_logic"
puts $_cfh "CTS clock buffers: $_n_clkbuf"
puts $_cfh "Tie cells (conb_1): $_n_tie"
puts $_cfh "Tap cells (tapvpwrvgnd_1): $_n_tap"
puts $_cfh "Endcap decap cells (decap_3): $_n_decap"
puts $_cfh "Filler cells (fill_*): $_n_fill"
close $_cfh

set _die [$_block getDieArea]
set _core [$_block getCoreArea]
set _dbu [$_block getDbUnitsPerMicron]
set _dfh [open "$RPT_DIR/openroad_die_core.txt" w]
puts $_dfh [format "Die (um):  (%.3f, %.3f) to (%.3f, %.3f) => %.3f x %.3f um (%.2f um^2)" \
    [expr {[$_die xMin]/double($_dbu)}] [expr {[$_die yMin]/double($_dbu)}] \
    [expr {[$_die xMax]/double($_dbu)}] [expr {[$_die yMax]/double($_dbu)}] \
    [expr {([$_die xMax]-[$_die xMin])/double($_dbu)}] \
    [expr {([$_die yMax]-[$_die yMin])/double($_dbu)}] \
    [expr {(([$_die xMax]-[$_die xMin])/double($_dbu))*(([$_die yMax]-[$_die yMin])/double($_dbu))}]]
puts $_dfh [format "Core (um): (%.3f, %.3f) to (%.3f, %.3f) => %.3f x %.3f um (%.2f um^2)" \
    [expr {[$_core xMin]/double($_dbu)}] [expr {[$_core yMin]/double($_dbu)}] \
    [expr {[$_core xMax]/double($_dbu)}] [expr {[$_core yMax]/double($_dbu)}] \
    [expr {([$_core xMax]-[$_core xMin])/double($_dbu)}] \
    [expr {([$_core yMax]-[$_core yMin])/double($_dbu)}] \
    [expr {(([$_core xMax]-[$_core xMin])/double($_dbu))*(([$_core yMax]-[$_core yMin])/double($_dbu))}]]
close $_dfh

write_def "$OUT_DIR/route.def"
write_verilog "$OUT_DIR/route.v"
write_verilog -include_pwr_gnd "$OUT_DIR/route_pwr.v"
write_db "$OUT_DIR/route.odb"

puts "STAGE 8 PASS: OpenROAD P&R, filler placement, and exports complete."
exit 0
