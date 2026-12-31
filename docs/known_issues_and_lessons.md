# Known Issues & Lessons Learned

## Issues Found & Status

| # | Problem | Cause | How Found | Status | Where to Look |
| :---: | :--- | :--- | :--- | :--- | :--- |
| 1 | Testbench exited `0` on failure and could hang forever | Used `$finish` without fail check; bare `wait(Done == 1)` | Code review & Part 1 mutation check | **Fixed** (Part 1) | [tb_code_converter.v](../tb_code_converter.v) |
| 2 | Formal stage proved nothing | `4_formal_verification.sby` had `../code_converter.v` (broke from repo root) and zero assertions (vacuous pass from `scripts/`) | Part 1 baseline `sby` run | **Fixed** (Part 1) | [formal/](../formal/code_converter.sby) |
| 3 | Verilator lint warnings (`DECLFILENAME`, `CASEINCOMPLETE`) | Top module `Code_Converter` in `code_converter.v`; no `default:` in `Control_Unit` output case | Part 1 baseline `verilator -Wall` | **Fixed** (Part 1) | [code_converter.v](../code_converter.v), [Makefile](../Makefile) |
| 4 | No Makefile, CI, LICENSE, or committed results | Initial commit only held RTL, TB, unverified scripts, and README | Repo audit | **Fixed** (Parts 1–2b) | [Makefile](../Makefile), [ci.yml](../.github/workflows/ci.yml), [reports/](../reports/sta_summary.txt) |
| 5 | Wrong README clone URL/tree & tape-out overclaim | Referenced `Binary-Gray-Code-Converter-RTL2GDSII` and called GDS "sent to foundry" | Repo audit | **Fixed** (Parts 1, 3) | [README.md](../README.md) |
| 6 | Mock DFT script & unverified stage scripts 5–13 | `3_dft_insertion.tcl` was commented-out pseudocode; stage scripts had broken hand-offs/flags/case | Part 2 script audit | **Fixed** (Part 2) | [flow/](../flow/openroad_flow.tcl) (DFT removed, noted as not implemented) |
| 7 | Relative `../` script paths & unused Docker/OpenLane setup | Scripts only worked inside `scripts/`; Docker not installed on owner's machine | Part 2 audit | **Fixed** (Part 2) | `Makefile` + `flow/` run from repo root; `config.json`/`install_eda.sh` removed |
| 8 | `count_shadow` unchecked against `Data_Path.count` | Duplicate counter had no assertion verifying equality | RTL inspection | **Fixed** (Part 1) | Formal invariant `f_count_shadow == f_count` in [code_converter_formal.v](../formal/code_converter_formal.v) |
| 9 | Missing protocol, property, and latency checks | TB only checked 512 input/output pairs | Part 1 review | **Fixed** (Part 1) | [tb_code_converter.v](../tb_code_converter.v), [docs/protocol.md](protocol.md) |
| 10 | Invalid `[all_inputs_except_clock]` in SDC | Non-existent OpenSTA command | Part 2 audit | **Fixed** (Part 2) | [sdc/code_converter.sdc](../sdc/code_converter.sdc) (`delete_from_list`) |
| 11 | Yosys picked DRC-excluded cells (`lpflow_*`, `and2_0`) | `abc` had no `-dont_use` list | Part 2 synth check | **Fixed** (Part 2) | [flow/synth.tcl](../flow/synth.tcl) |
| 12 | GLS failed `done_low_after_start_drops` & showed `32` cycles | `-DUNIT_DELAY='#1'` (1 ns/gate) exceeded TB's `#1` ns sample window | Part 2 GLS run | **Fixed** (Part 2) | [Makefile](../Makefile) (`-DUNIT_DELAY='#0.01'`) |
| 13 | Fast-corner hold violation (`ff`: `-0.225 ns`) | Single-corner `tt` `repair_timing` didn't see `ff` (`1.95 V, -40°C`) with `1.0 ns` uncertainty | Part 2 `sta_corners.tcl` | **Fixed** (Part 2b) | [flow/openroad_flow.tcl](../flow/openroad_flow.tcl) (`define_corners tt ss ff`, `-hold_margin 0.0`) |
| 14 | Corner-aware `-hold_margin 0.10` hit `RSZ-0060` | `101` hold buffers hit max buffer cap trying to clear `1.10 ns` at `ff` | Part 2b Point A | **Fixed** (Part 2b) | Changed to `-hold_margin 0.0` (`91` hold buffers, all 3 corners MET) |
| 15 | Magic DRC `COUNT: 21` (`met3.6` min-area `< 0.24 µm²`) | 5 short `0.23 µm` `M2M3_PR → M3M4_PR` signal/clock hops accepted by OpenROAD | Part 2 `make signoff` | **Fixed** (Part 2b) | Routed signals & clock on `met1-met3` → `COUNT: 0` |
| 16 | `gds_lvs.sh` hung on `netgen` version check | `$(netgen -batch quit 2>&1 \| head -n 1)` hung inside subshell pipe | Part 2 host run | **Fixed** (Part 2) | [flow/gds_lvs.sh](../flow/gds_lvs.sh) (`</dev/null`, `sed -n '1p'`) |
| 17 | Magic failed to find `sky130A.tech` | `sky130A.magicrc` fell back to Volare `build/` path without `$PDK_ROOT` | Part 2 host run | **Fixed** (Part 2) | [flow/gds_lvs.sh](../flow/gds_lvs.sh) exports `PDK_ROOT` |
| 18 | Netgen failed with `no such variable ::env(SPICE_IN)` | `SPICE_IN` wasn't exported to `netgen` | Part 2 host run | **Fixed** (Part 2) | [flow/gds_lvs.sh](../flow/gds_lvs.sh) |
| 19 | Magic `plot svg` failed under `-dnull` | Requires `-d XR` (CAIRO); `plot pnm` produces `3.4M` PNM | Part 2b host test | **Replaced** (Part 2b) | [flow/def_to_svg.py](../flow/def_to_svg.py) → `reports/layout.svg` (`129.4 KB`) |
| 20 | `report_worst_slack -corner` invalid in OpenSTA 2.6.0 | Flag unsupported on `report_worst_slack` | Part 2 `sta_corners.tcl` | **Fixed** (Part 2) | Removed from [flow/sta_corners.tcl](../flow/sta_corners.tcl) |

## Key Engineering Lessons

1. **Always prove your checks can fail**: A testbench that ends with `$finish` and a formal config with no assertions both report green on broken designs. Test with deliberate mutations.
2. **Respect tool-native visibility**: Yosys's `read_verilog` silently treats cross-module hierarchical refs as undriven wires. Guard formal observation ports with `` `ifdef FORMAL `` and confirm synthesis invariance.
3. **Exclude DRC-problem cells at synthesis**: Passing `drc_exclude.cells` to ABC prevents OpenROAD/Magic surprises before P&R even starts.
4. **Flatten before OpenROAD import**: OpenROAD `v2.0-17598` can sever feedthrough `assign`s in unflattened netlists; always run a Stage 0 top-level port check (`0` disconnected) before placing.
5. **Never sign off on a single corner**: `tt` passed cleanly (`+0.191 ns` hold) while `ff` failed (`-0.225 ns`). Always run `tt`, `ss`, and `ff` — and verify `tt` matches the flow's own report.
6. **Watch unit-delay scaling in GLS**: `#1` with `timescale 1ns/1ps` adds 1 ns *per gate*, which breaks testbenches that sample `#1` ns after `posedge clk`.
7. **Check real DRC coordinates, don't guess**: All `21` Magic DRC entries pointed to 5 exact `0.23 µm` `met3` via-hops (`M2M3_PR → M3M4_PR`), solved cleanly by routing signals/clock on `met1-met3` (`COUNT: 0`).
8. **Report honest limitations**: Keep generated binaries untracked, label DEF plots honestly as non-GDS renders, and state clearly what was not run or implemented (DFT, multi-corner RC extraction, foundry signoff).
