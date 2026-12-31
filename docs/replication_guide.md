# Replication Guide

Exact steps, tool versions, commands, expected outputs, and runtimes to reproduce every result in this repository from a fresh clone.

## Tools & Versions Used

| Tool | Exact Version Recorded | Source / Location |
| :--- | :--- | :--- |
| `iverilog` / `vvp` | `14.0 (devel) (s20260301-1260-gfd4a65b20-dirty)` | [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) (`/home/somasai/oss-cad-suite/bin`) |
| `verilator` | `5.055 devel rev v5.054-354-g005ee501b (mod)` | OSS CAD Suite |
| `yosys` | `0.71+77 (git sha1 11d972c20, Release, Clang /usr/bin/clang++ 21.1.8)` | OSS CAD Suite |
| `sby` | `v0.71-7-gb21f778` (`yices 2.8.0`, `z3 4.15.5`, `bitwuzla 0.9.1`, `boolector 3.2.4`) | OSS CAD Suite |
| `openroad` | `v2.0-17598-ga008522d8` | Local build (`/home/somasai/tools/environment`) |
| `sta` | `2.6.0` | Bundled with OpenROAD |
| `magic` | `8.3.722` | Built from source (`/usr/local/bin/magic`) |
| `netgen` | `1.5.337 compiled on Wed Dec 30 12:12:29 PM IST 2026` | Built from source (`/usr/local/bin/netgen`) |
| `python3` | `3.14.9` (`stdlib` only required; no `numpy`/`matplotlib` needed) | System Python |
| `sky130A` PDK | `0fe599b2afb6708d281543108caf8310912f54af` | Volare (`~/.volare/volare/sky130/versions/*/sky130A`) |

*Environment setup used on the reference machine:*
```bash
export PATH="/home/somasai/oss-cad-suite/bin:$PATH"
source /home/somasai/tools/environment
```

*For simulation/lint/generic synthesis only (without the ASIC flow)*, Ubuntu apt packages (`sudo apt-get install iverilog verilator yosys python3`) match what [ci.yml](../.github/workflows/ci.yml) installs.

## Clone & Verify

```bash
git clone https://github.com/i-am-somasai/code_converter_project.git
cd code_converter_project
```

## Make Targets & Expected Results

| Target | Command | Observed Runtime | Expected Key Output |
| :--- | :--- | :---: | :--- |
| Lint | `make lint` | `< 1 s` | Exit `0`, 0 warnings (named `-Wno-DECLFILENAME` waiver) |
| Exhaustive sim | `make sim` | `< 1 s` | `512/512` exhaustive, `256/256` adj, `256/256` round-trip, `7/7` protocol, `latency=31 cycles` |
| Python cross-check | `make test` | `< 1 s` | `COMPARE PASSED: 512/512 RTL vectors match Python golden model` + self-test PASS |
| Single conversion | `make convert MODE=b2g VALUE=0x5A` | `< 1 s` | `OUT=0x77 (01110111) latency=31 cycles` (also accepts `MODE=g2b` or `BIN=01011010`) |
| Formal verification | `make formal` | `~14 s` | `formal_prove`: `DONE (PASS, rc=0)` (`abc pdr`, 12 s); `formal_cover`: `DONE (PASS, rc=0)` (`yices`, 2 s) |
| SKY130 synthesis | `make synth` | `< 1 s` | `164` cells (`28` FFs), `1487.677 µm²`, `0` latches, `0` DRC-excluded cells |
| Pre-PnR GLS | `make gls` | `~2 s` | `512/512` + properties + `7/7` protocol + `512/512` Python match |
| OpenROAD P&R | `make pnr` | `~50 s` | `21` ports / `0` disconnected, `0` OpenROAD DRC, `0` antenna, `444` instances, `2595 µm²` (`84%`) |
| Multi-corner STA | `make sta` | `~2 s` | `tt +4.636/+0.248`, `ss +0.585/+0.460`, `ff +4.753/+0.072` (all MET, `0` DRV) |
| Post-route GLS | `make gls_postroute` | `~2 s` *(runs `pnr`)* | `512/512` + properties + `7/7` protocol + `512/512` Python match |
| Magic + Netgen | `make signoff` *(alias: `make gds`)* | `~11 s` | Magic DRC `COUNT: 0` (`10 s`); Netgen `Final result: Circuits match uniquely.` (`1 s`) |
| Layout SVG | `make render` | `< 1 s` | `Wrote reports/layout.svg (129.4 KB): 444 cells, 21 pins, 113 PDN segs, 684 wire segs` |
| Clean | `make clean` | `< 1 s` | Removes `build/`, `sim.vvp`, `dump.vcd`, `obj_dir/` |

*(Note: `make gds` is an alias for `make signoff`. Override `PDK_DIR=/path/to/sky130A` if your PDK is not under `~/.volare/volare/sky130/versions/*/sky130A`.)*

## Untracked Build Outputs (Gitignored)

All large/binary outputs live under `build/` and are excluded by [.gitignore](../.gitignore):

| Path | Approximate Size | Purpose |
| :--- | :---: | :--- |
| `build/magic/Code_Converter.gds` | `788K` | Final streamed GDSII layout |
| `build/magic/Code_Converter.spice` | `~79K` | Magic-extracted SPICE netlist for LVS |
| `build/openroad/route.odb` | `~2.0M` | Post-filler OpenROAD database |
| `build/openroad/route_pre_fill.odb` | `~1.9M` | Pre-filler OpenROAD database (used by `sta_corners.tcl`) |
| `build/openroad/route.spef` | `~195K` | Extracted nominal SPEF |
| `build/openroad/route.def` | `~127K` | Post-route DEF (input to Magic & `def_to_svg.py`) |
| `build/openroad/route_pwr.v` | `~59K` | Powered post-route Verilog (input to Netgen LVS) |
| `build/openroad/route.v` | `~34K` | Post-route Verilog without power pins (input to `gls_postroute`) |
| `build/synth_netlist.v` | `~19K` | Flattened Yosys SKY130 netlist |
| `build/dump.vcd` | varies | VCD waveform from `make sim` |
| `build/formal_prove/`, `build/formal_cover/` | varies | SymbiYosys work directories |
