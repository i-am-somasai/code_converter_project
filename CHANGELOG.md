# Changelog

All notable changes to this project are documented in this file.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
*No Git tags have been created yet; the repository owner plans to tag `v1.0.0` after this branch merges.*

## [Unreleased]

### Added
- **Documentation suite** (Part 3): concise [README.md](README.md) with live `master` CI badge, plus [docs/overview.md](docs/overview.md), [docs/architecture.md](docs/architecture.md), [docs/protocol.md](docs/protocol.md), [docs/verification.md](docs/verification.md), [docs/replication_guide.md](docs/replication_guide.md), [docs/physical_design.md](docs/physical_design.md), [docs/known_issues_and_lessons.md](docs/known_issues_and_lessons.md), [docs/troubleshooting.md](docs/troubleshooting.md), and this `CHANGELOG.md`.
- **Verification & repository hardening** (Part 1, PR #1 `9bfd750`):
  - `Makefile` (`lint`, `sim`, `vectors`, `test`, `formal`, `convert`, `clean`), MIT `LICENSE` (`Gaganam H V S M Soma Sai`, 2026), updated `.gitignore`, and GitHub Actions CI (`.github/workflows/ci.yml` for `master` and `main`).
  - Hardened `tb_code_converter.v` (`$fatal(1, ...)` non-zero exit, 64-cycle watchdog, X checks, Gray adjacency & RTL round-trip properties, 7 directed protocol tests, constant `31`-cycle latency measurement, and `+MODE`/`+VALUE`/`+BIN` CLI).
  - Pure-Python reference tools: `python/golden_model.py`, `python/gen_vectors.py`, `python/compare.py`.
  - Real unbounded formal verification (`formal/code_converter_formal.v`, `formal/code_converter.sby`: `abc pdr` proof + `smtbmc yices` covers), with `` `ifdef FORMAL `` observation ports in `code_converter.v`.
  - `default:` branch in `Control_Unit` output case resolving `CASEINCOMPLETE`.
- **Real SKY130 RTL-to-GDSII flow** (Part 2, PR #2 `4c2b64f`):
  - `flow/synth.tcl` (Yosys SKY130, `drc_exclude.cells` exclusion, flatten before write), `flow/openroad_flow.tcl` (Stage 0 port check, floorplan, tapcell/endcaps, PDN, CTS, routing, RC extraction, fillers), `flow/sta_corners.tcl` (`tt`/`ss`/`ff`), `flow/magic_gds_drc_ext.tcl`, `flow/netgen_lvs.tcl`, `flow/gds_lvs.sh`.
  - Pre-PnR and post-route gate-level simulation (`make gls`, `make gls_postroute`) passing `512/512` + properties + protocol.
  - Committed summary reports in `reports/` (`synth_*`, `openroad_*`, `sta_*`, `magic_drc_summary.txt`, `netgen_lvs_summary.txt`).
- **Physical closure & layout SVG** (Part 2b, PR #3 `5da905f`):
  - Multi-corner (`tt`/`ss`/`ff`) timing repair in `flow/openroad_flow.tcl` (`-hold_margin 0.0`), closing fast-corner hold from `-0.225 ns` to `+0.072 ns`.
  - Restricted signal & clock routing to `met1-met3`, reducing Magic `drc(full)` from `COUNT: 21` (`met3.6`) to `COUNT: 0` while preserving Netgen LVS `Circuits match uniquely.` (`260/260` merged devices, `273/273` nets, `21/21` pins).
  - Stdlib-only DEF-to-SVG layout renderer (`flow/def_to_svg.py`) wired to `make render`, generating `reports/layout.svg` (`129.4 KB`).

### Changed
- Fixed `sdc/code_converter.sdc` invalid `[all_inputs_except_clock]` to `[delete_from_list [all_inputs] [get_ports clk]]`.
- Fixed `README.md` clone URL/folder name (`code_converter_project`) and removed tape-out overclaims.
- Fixed `flow/gds_lvs.sh` to avoid `netgen` pipe hang, export `PDK_ROOT` for `sky130A.magicrc`, and pass `SPICE_IN` and `MAGIC_EXT_USE_GDS=1` to Netgen.

### Removed
- Unverified legacy scripts (`scripts/1_*.sh` through `scripts/13_*.tcl`, including the commented-out mock `3_dft_insertion.tcl`), `config.json`, `install_eda.sh`, and non-functional headless Magic `plot svg` script (`flow/render_layout.tcl`).

## [0.1.0] - 2026-03-10

### Added
- Initial commit (`f58ecd5`): `code_converter.v` (8-bit bit-serial Binary ↔ Gray Moore FSM), `tb_code_converter.v`, `sdc/code_converter.sdc`, draft `scripts/`, `config.json`, `install_eda.sh`, `.gitignore`, and initial `README.md`.
