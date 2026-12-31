# Yosys synthesis script for Code_Converter targeting SKY130 sky130_fd_sc_hd
# Usage (from repository root): yosys -c flow/synth.tcl
yosys -import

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

set DESIGN_NAME "Code_Converter"
set pdk_dir [resolve_sky130_pdk]
set lib_file "$pdk_dir/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__tt_025C_1v80.lib"

if {$pdk_dir eq "" || ![file exists $lib_file]} {
    puts stderr "ERROR: SKY130 liberty file not found. Set PDK_ROOT or install sky130A via volare."
    exit 1
}

file mkdir build reports

# Read RTL (do not pass -DFORMAL so observation ports are excluded)
read_verilog code_converter.v

# Elaborate and run generic synthesis
hierarchy -check -top $DESIGN_NAME
synth -top $DESIGN_NAME

# Build ABC dont_use list from SKY130 drc_exclude.cells (plus probe/lpflow cells)
set excl_args {}
set drc_excl_file "$pdk_dir/libs.tech/openlane/sky130_fd_sc_hd/drc_exclude.cells"
if {[file exists $drc_excl_file]} {
    set fh [open $drc_excl_file r]
    while {[gets $fh line] >= 0} {
        set line [string trim $line]
        if {$line ne "" && ![string match "#*" $line]} {
            lappend excl_args -dont_use $line
        }
    }
    close $fh
    puts "Loaded DRC-excluded cells from $drc_excl_file"
}
lappend excl_args -dont_use "*probe*"

# Map flip-flops and combinational logic to sky130_fd_sc_hd tt_025C_1v80
# Target clock period is 10 ns (10000 ps) matching sdc/code_converter.sdc.
read_liberty -lib $lib_file
dfflibmap -liberty $lib_file
abc -liberty $lib_file -D 10000 {*}$excl_args
opt_clean -purge

# Check for netlist problems (undriven/loops/multiple drivers)
check -assert

# Report hierarchical stats before flatten
tee -o reports/synth_stats.txt stat -liberty $lib_file

# Check explicitly for latches
tee -o reports/synth_latches.txt select -list t:*dlatch* t:*latch*

# Flatten BEFORE write_verilog so OpenROAD v2.0-17598 cannot sever submodule
# feedthrough assigns during netlist import.
flatten
opt_clean -purge
tee -a reports/synth_stats.txt stat -liberty $lib_file
tee -o reports/synth_longest_path.txt ltp -noff

# Write structural Verilog netlist
set out_netlist "build/synth_netlist.v"
write_verilog -noattr $out_netlist

puts "Synthesis completed -> $out_netlist"
