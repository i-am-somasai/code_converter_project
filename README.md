# Binary ↔ Gray Code Converter (`code_converter_project`)

[![CI](https://github.com/i-am-somasai/code_converter_project/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/i-am-somasai/code_converter_project/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

An 8-bit, bidirectional **Binary ↔ Gray code converter** implemented in Verilog as a Control Unit + Data Path Moore FSM (`Code_Converter`), verified with exhaustive simulation, Python cross-checking, unbounded formal proof, and gate-level simulation, and taken through an open-source **SkyWater SKY130** RTL-to-GDSII flow (`Yosys` → `OpenROAD` → `Magic` → `Netgen`).

> **Scope note:** This project is an educational RTL, verification, and physical-design exercise. Its GDSII output has **not** been submitted to a foundry or fabrication-signed-off, DFT/scan insertion is not implemented, and multi-corner timing uses nominal global-route RC estimates.

## Why Gray Code?

In Gray code, any two consecutive values (including wrap-around from `255` to `0`) differ in **exactly one bit**. That avoids multi-bit transition glitches in rotary/position encoders and makes FIFO read/write pointers safer to synchronize across asynchronous clock domains.

## Results at a Glance

| Stage | Result | Source |
| :--- | :--- | :--- |
| **Lint** (`Verilator 5.055`) | Pass (0 warnings with named `-Wno-DECLFILENAME` waiver) | [Makefile](Makefile) |
| **RTL Simulation** (`Icarus 14.0`) | `512/512` exhaustive, `256/256` adjacency, `256/256` round-trip, `7/7` protocol, `512/512` Python match, constant `31`-cycle latency | [tb_code_converter.v](tb_code_converter.v) |
| **Formal** (`SBY v0.71`) | `prove` (`abc pdr`): PASS (unbounded); `cover` (`yices`): 3/3 reached at step 33 | [formal/code_converter.sby](formal/code_converter.sby) |
| **SKY130 Synthesis** (`Yosys 0.71+77`) | `164` cells (`28` FFs), `1487.677 µm²` (`47.60%` seq), `0` latches, `0` DRC-excluded cells | [reports/synth_stats.txt](reports/synth_stats.txt) |
| **Gate-Level Sim** (pre-PnR & post-route) | `512/512` exhaustive + properties + `7/7` protocol + `512/512` Python match | [docs/verification.md](docs/verification.md) |
| **P&R** (`OpenROAD v2.0-17598`) | Die `77.495 × 77.495 µm`, `444` instances (`2595 µm²`, `84%` util), `0` OpenROAD DRC, `0` antenna, `0` floating nets, `0` disconnected ports, `0.819 mW` (`tt`) | [reports/openroad_summary.txt](reports/openroad_summary.txt) |
| **Timing @ 100 MHz** (nominal RC) | `tt`: `+4.636 / +0.248 ns` · `ss`: `+0.585 / +0.460 ns` (`Fmax ≈ 106.21 MHz`) · `ff`: `+4.753 / +0.072 ns` | [reports/sta_summary.txt](reports/sta_summary.txt) |
| **Magic DRC** (`8.3.722`, `drc(full)`) | `COUNT: 0` | [reports/magic_drc_summary.txt](reports/magic_drc_summary.txt) |
| **Netgen LVS** (`1.5.337`) | `Circuits match uniquely.` (`260/260` merged devices, `273/273` nets, `21/21` pins) | [reports/netgen_lvs_summary.txt](reports/netgen_lvs_summary.txt) |
| **GDSII** (untracked, gitignored) | `build/magic/Code_Converter.gds` (`788K`) | [docs/physical_design.md](docs/physical_design.md) |

![Code_Converter layout drawn from build/openroad/route.def (not a GDS render)](reports/layout.svg)

*Layout drawn directly from `build/openroad/route.def` by [flow/def_to_svg.py](flow/def_to_svg.py) (`444` cells, `21` pins, `8` `met4/met5` PDN stripes, `684` wire segments — not a transistor-level GDS render).*

## Quick Start

```bash
git clone https://github.com/i-am-somasai/code_converter_project.git
cd code_converter_project

# 1. Run lint, exhaustive RTL simulation, Python cross-check, and formal proof
make lint test formal

# 2. Convert a single 8-bit value (Binary -> Gray, Gray -> Binary)
make convert MODE=b2g VALUE=0x5A
make convert MODE=g2b VALUE=0x77

# 3. Rebuild the full SKY130 physical flow (requires Yosys, OpenROAD, Magic, Netgen, sky130A)
make synth pnr sta signoff gls gls_postroute render
```

Expected conversion output:
```text
Python: MODE=b2g IN=0x5A (01011010) OUT=0x77 (01110111)
MODE=b2g IN=0x5a (01011010) OUT=0x77 (01110111) latency=31 cycles
```

## Documentation

| Document | Contents |
| :--- | :--- |
| [docs/overview.md](docs/overview.md) | B2G/G2B algorithms, worked 8-bit examples, 4-bit table, combinational vs bit-serial comparison |
| [docs/architecture.md](docs/architecture.md) | Datapath + Control Unit block diagram, 9-state FSM diagram, control signals, ports |
| [docs/protocol.md](docs/protocol.md) | Handshake rules, `31`-cycle latency, edge-case behaviour, timing diagrams |
| [docs/verification.md](docs/verification.md) | Exhaustive/property/protocol tests, Python cross-check, formal proof, GLS, mutations, CI |
| [docs/replication_guide.md](docs/replication_guide.md) | Tool versions, setup, every `make` target, runtimes, untracked outputs |
| [docs/physical_design.md](docs/physical_design.md) | SKY130 flow diagram, floorplan/PDN, synthesis, timing, DRC/LVS, limitations |
| [docs/known_issues_and_lessons.md](docs/known_issues_and_lessons.md) | Issues 1–9 plus Part 1/2/2b findings and engineering lessons |
| [docs/troubleshooting.md](docs/troubleshooting.md) | Common errors and fixes |
| [CHANGELOG.md](CHANGELOG.md) | Version history (`Keep a Changelog` format) |

## Repository Structure

```text
code_converter_project/
├── .github/
│   └── workflows/
│       └── ci.yml
├── .gitignore
├── CHANGELOG.md
├── LICENSE
├── Makefile
├── README.md
├── code_converter.v
├── docs/
│   ├── architecture.md
│   ├── known_issues_and_lessons.md
│   ├── overview.md
│   ├── physical_design.md
│   ├── protocol.md
│   ├── replication_guide.md
│   ├── troubleshooting.md
│   └── verification.md
├── flow/
│   ├── def_to_svg.py
│   ├── gds_lvs.sh
│   ├── magic_gds_drc_ext.tcl
│   ├── netgen_lvs.tcl
│   ├── openroad_flow.tcl
│   ├── sta_corners.tcl
│   └── synth.tcl
├── formal/
│   ├── code_converter.sby
│   └── code_converter_formal.v
├── python/
│   ├── compare.py
│   ├── gen_vectors.py
│   └── golden_model.py
├── reports/
│   ├── layout.svg
│   ├── magic_drc_summary.txt
│   ├── netgen_lvs_summary.txt
│   ├── openroad_antenna.rpt
│   ├── openroad_cell_counts.txt
│   ├── openroad_die_core.txt
│   ├── openroad_drc.rpt
│   ├── openroad_floating_nets.rpt
│   ├── openroad_hold.rpt
│   ├── openroad_parasitics_after.rpt
│   ├── openroad_parasitics_before.rpt
│   ├── openroad_port_check.txt
│   ├── openroad_power.rpt
│   ├── openroad_setup.rpt
│   ├── openroad_summary.txt
│   ├── openroad_tns.rpt
│   ├── openroad_whs.rpt
│   ├── openroad_wns.rpt
│   ├── openroad_wns_slack.rpt
│   ├── sta_corners.rpt
│   ├── sta_summary.txt
│   ├── synth_latches.txt
│   ├── synth_longest_path.txt
│   └── synth_stats.txt
├── sdc/
│   └── code_converter.sdc
└── tb_code_converter.v
```

## License

MIT License — Copyright (c) 2026 Gaganam H V S M Soma Sai. See [LICENSE](LICENSE).
