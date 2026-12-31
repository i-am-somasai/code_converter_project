# Troubleshooting

Quick fixes for common errors when building or verifying `code_converter_project`. For root causes and history, see [docs/known_issues_and_lessons.md](known_issues_and_lessons.md).

## `FileNotFoundError: '../code_converter.v'` in SymbiYosys
Run formal verification from the **repository root** using `make formal` (which runs `formal/code_converter.sby`). Do not run old relative configs from subdirectories.

## `make convert` rejects your input
`make convert` validates inputs strictly to 8 bits (`0x00`–`0xFF`, or `1..8` binary digits via `BIN=...`):
```bash
make convert MODE=b2g VALUE=0x5A
make convert MODE=g2b VALUE=0x77
make convert MODE=b2g BIN=01011010
```

## `verilator` reports `DECLFILENAME`
Running `verilator --lint-only -Wall --top-module Code_Converter code_converter.v` directly reports `DECLFILENAME` because module `Code_Converter` lives in `code_converter.v`. Use `make lint`, which applies the documented `-Wno-DECLFILENAME` waiver.

## `make synth` / `make pnr` cannot find `sky130A`
Set `PDK_ROOT` to the parent directory containing `sky130A/`:
```bash
export PDK_ROOT=/path/to/pdk_parent   # must contain sky130A/
make synth pnr sta
```

## Magic says `Could not find file .../sky130/build/.../sky130A.tech`
Volare's `sky130A.magicrc` falls back to an old `build/` path when `$PDK_ROOT` is unset. Always run `make signoff` (which exports `PDK_ROOT="$(dirname "$PDK_DIR")"` automatically), or export `PDK_ROOT` manually before invoking Magic.

## `make signoff` hangs or says `magic not found` inside VS Code Flatpak
- If running inside a Flatpak-packaged editor, `/usr/local/bin/magic` and `/usr/local/bin/netgen` on the host are hidden inside the sandbox. Run `make signoff` from your regular host terminal.
- Ensure you are on the latest `master` (which passes `</dev/null` and avoids `head -n 1` subshell hangs in [flow/gds_lvs.sh](../flow/gds_lvs.sh)).

## `make gls` fails `done_low_after_start_drops` with `latency=32`
Do not compile SKY130 cell models with `-DUNIT_DELAY='#1'` (1 ns per gate). Use `make gls` / `make gls_postroute`, which pass `-DFUNCTIONAL -DUNIT_DELAY='#0.01'` (10 ps per gate).

## Magic `plot svg` prints `Must be running in mode "-d XR" (CAIRO)`
In headless `-dnull` mode, Magic 8.3.722 does not support `plot svg`. Use `make render`, which runs [flow/def_to_svg.py](../flow/def_to_svg.py) to generate [reports/layout.svg](../reports/layout.svg) from `build/openroad/route.def` using Python's standard library.
