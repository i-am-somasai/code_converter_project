# Physical Design Flow & Results (SKY130)

## Flow Overview

*Note: Mermaid flowchart is **not rendered locally** (`mmdc` is not installed).*

```mermaid
flowchart TD
    RTL["code_converter.v + sdc/code_converter.sdc"] --> SYNTH["Yosys (flow/synth.tcl)<br/>sky130_fd_sc_hd tt_025C_1v80, flatten"]
    SYNTH --> GLS1["Pre-PnR GLS (make gls)<br/>512/512 + properties + protocol"]
    SYNTH --> PNR["OpenROAD P&R (flow/openroad_flow.tcl)<br/>Stage 0 port check, multi-corner tt/ss/ff, met1-met3"]
    PNR --> STA["Multi-Corner STA (flow/sta_corners.tcl)<br/>tt / ss / ff nominal global-route RC"]
    PNR --> GLS2["Post-Route GLS (make gls_postroute)<br/>512/512 + properties + protocol"]
    PNR --> SVG["DEF-to-SVG (flow/def_to_svg.py)<br/>reports/layout.svg (129.4 KB)"]
    PNR --> MAGIC["Magic 8.3.722 (flow/magic_gds_drc_ext.tcl)<br/>GDSII (788K), drc(full), SPICE extract"]
    MAGIC --> LVS["Netgen 1.5.337 (flow/netgen_lvs.tcl)<br/>vs route_pwr.v + sky130_fd_sc_hd.spice"]
```

## Floorplan, PDN & Routing Choices

- **Die / Core** ([openroad_die_core.txt](../reports/openroad_die_core.txt)):
  - Die: `77.495 × 77.495 µm` (`6005.48 µm²`)
  - Core: `57.040 × 54.400 µm` (`3102.98 µm²`), `20` rows of `124` `unithd` sites (`10 µm` core margin snapped to site grid)
  - Utilization: `45%` target → `48%` post-floorplan → `52%` post-resize → **`84%`** (`2595 µm²`) after multi-corner hold repair (`91` hold buffers)
- **Tapcells & Endcaps**: `tapvpwrvgnd_1` at `13 µm` distance (`44` cells) and `decap_3` endcaps (`40` cells), plus `101` `fill_*` fillers (`fill_8/4/2/1`) inserted after routing.
- **PDN**: `met1` followpins (`0.48 µm`), `met4` vertical and `met5` horizontal stripes (`1.60 µm` width, `25.0 µm` pitch, `13.0 µm` offset) connected `met1↔met4↔met5`.
- **Signal & Clock Routing Layers**: Restricted to **`met1-met3`** (after baseline `met1-met5` routing left 5 short `0.23 µm` `M2M3_PR → M3M4_PR` hops below Magic's `met3.6` `0.24 µm²` min-area rule). Restricting to `met1-met3` gave `6263 µm` total wire (`met1: 2562`, `met2: 3220`, `met3: 479`, `met4: 0`, `met5: 0`), `1702` vias, `0` OpenROAD DRC, and **`COUNT: 0`** in Magic DRC.
- **Multi-Corner Timing Repair**: [flow/openroad_flow.tcl](../flow/openroad_flow.tcl) loads `tt`, `ss`, and `ff` with `define_corners` so `repair_timing -setup -hold -hold_margin 0.0` closes hold across all three corners directly (single-corner `tt` repair had left `ff` hold at `-0.225 ns`).
- **DRC-excluded cells**: [flow/synth.tcl](../flow/synth.tcl) passes `drc_exclude.cells` + `*probe*` to ABC `-dont_use`, preventing `lpflow_*` and `and2_0` cells from entering the netlist.

## Synthesis Summary ([reports/synth_stats.txt](../reports/synth_stats.txt))

| Metric | Value |
| :--- | :---: |
| Target library | `sky130_fd_sc_hd__tt_025C_1v80.lib` |
| Total cells (flattened) | `164` |
| Flip-flops | `28` (`22 dfrtp_1`, `6 dfstp_1`) |
| Total cell area | `1487.677 µm²` (`708.179 µm²` / `47.60%` sequential) |
| Latches | `0` ([synth_latches.txt](../reports/synth_latches.txt)) |
| DRC-excluded cell overlap | `0` |

## OpenROAD Instance Counts & Power

From [openroad_cell_counts.txt](../reports/openroad_cell_counts.txt) and [openroad_power.rpt](../reports/openroad_power.rpt) (`tt_025C_1v80`, `100 MHz`, OpenSTA default switching activity):

| Category | Count | | Power Group | Power | Share |
| :--- | :---: | :---: | :--- | :---: | :---: |
| Logic + FF cells (incl. `91` hold buffers) | `256` | | Sequential | `1.95e-04 W` | `23.8%` |
| CTS `clkbuf_4` | `3` | | Combinational | `5.53e-04 W` | `67.5%` |
| Tie cells (`conb_1`) | `0` | | Clock | `7.11e-05 W` | `8.7%` |
| Tap cells (`tapvpwrvgnd_1`) | `44` | | Macro / Pad | `0.00e+00 W` | `0.0%` |
| Endcap decaps (`decap_3`) | `40` | | **Total** | **`8.19e-04 W` (`0.819 mW`)** | `100.0%` |
| Fillers (`fill_*`) | `101` | | Internal / Switching / Leakage | `64.6%` / `35.4%` / `0.0%` (`1.37e-09 W`) | — |
| **Total instances** | **`444`** | | | | |

## Multi-Corner STA @ 100 MHz ([reports/sta_summary.txt](../reports/sta_summary.txt))

SDC: [sdc/code_converter.sdc](../sdc/code_converter.sdc) (`10.000 ns` period, `1.000 ns` clock uncertainty, `0.5 ns` clock transition, `2.0 ns`/`0.5 ns` max/min I/O delays, `inv_2` input driver, `0.05 pF` output load). Database: `build/openroad/route_pre_fill.odb`.

| Corner | Library | Setup Slack | Recovery | Hold Slack | Removal | DRV |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| **`tt`** | `tt_025C_1v80` | `+4.636 ns` (MET) | `+5.532 ns` | `+0.248 ns` (MET) | `+0.314 ns` | `0` |
| **`ss`** | `ss_100C_1v60` | `+0.585 ns` (MET) | `+4.017 ns` | `+0.460 ns` (MET) | `+1.191 ns` | `0` |
| **`ff`** | `ff_n40C_1v95` | `+4.753 ns` (MET) | `+5.998 ns` | `+0.072 ns` (MET) | `+0.053 ns` | `0` |

- **`tt` validation vs OpenROAD Stage 8**: setup `+4.636` vs `+4.636` (`Δ = 0.000 ns`); hold `+0.248` vs `+0.248` (`Δ = 0.000 ns`).
- **Worst setup paths**: `tt`/`ff` `Start → Data_out[0]`; `ss` `_171_ → _266_` (`arrival 8.719 ns`, `required 9.303 ns`).
- **Worst hold paths**: `tt`/`ss` `Start → Data_out[6]`; `ff` `_169_ → _169_` (`arrival 1.275 ns`, `required 1.202 ns`).
- **Estimated `Fmax` at `ss`**: **`106.21 MHz`** (`T_min = 10.000 - 0.585 = 9.415 ns`, incl. `1.000 ns` uncertainty).
- **Parasitic annotation**: `1` unannotated driver (`clkload0/Y` dummy CTS load buffer); `0` partially unannotated.

## Physical Verification & Signoff

| Check | Result | Report |
| :--- | :--- | :--- |
| Stage 0 port check | `21 ports, 0 disconnected` | [openroad_port_check.txt](../reports/openroad_port_check.txt) |
| OpenROAD detailed-route DRC | `0` violations | [openroad_drc.rpt](../reports/openroad_drc.rpt) |
| Antenna check | `0` net violations, `0` pin violations | [openroad_antenna.rpt](../reports/openroad_antenna.rpt) |
| Floating nets | `0` | [openroad_floating_nets.rpt](../reports/openroad_floating_nets.rpt) |
| Magic `drc(full)` (`8.3.722`) | `COUNT: 0` | [magic_drc_summary.txt](../reports/magic_drc_summary.txt) |
| Netgen LVS (`1.5.337`) | `Final result: Circuits match uniquely.` (`260/260` merged devices, `273/273` nets, `21/21` pins) | [netgen_lvs_summary.txt](../reports/netgen_lvs_summary.txt) |
| GDSII stream-out | `build/magic/Code_Converter.gds` (`788K`, untracked) | generated by `make signoff` |

## Limitations

- **No DFT / scan insertion**: Legacy mock `scripts/3_dft_insertion.tcl` was removed in Part 2. No scan chains exist.
- **Nominal global-route RC only**: Multi-corner STA uses OpenROAD's nominal global-route RC estimator rather than multi-corner extracted SPEFs (corner-specific RC extraction, OCV/POCV, and crosstalk/SI are not modeled).
- **Default power activity**: Reported power (`0.819 mW`) uses OpenSTA's default switching activity, not a VCD-annotated workload.
- **Not a tape-out or foundry submission**: No padring, ESD, seal ring, metal fill (`generate_fill.py`), or foundry signoff checks were run.
- **Layout image is DEF-based**: [reports/layout.svg](../reports/layout.svg) is drawn from `build/openroad/route.def` (`flow/def_to_svg.py`), not a transistor-level GDS render (Magic's `-dnull` build cannot emit SVG; `plot pnm` worked on host producing a `3.4M` PNM).
