# Verification

## Summary

| Verification Layer | Tool | Result |
| :--- | :--- | :--- |
| Lint | `Verilator 5.055` (`-Wall -Wno-DECLFILENAME`) | Pass, 0 warnings |
| Exhaustive RTL simulation | `Icarus Verilog 14.0` (`-Wall`) | `512/512` passed (`256` B2G + `256` G2B), constant `31`-cycle latency |
| Property checks (in RTL) | [tb_code_converter.v](../tb_code_converter.v) | `256/256` Gray adjacency (incl. `255→0` wrap), `256/256` RTL round-trip (`B2G→G2B`) |
| Directed protocol tests | [tb_code_converter.v](../tb_code_converter.v) | `7/7` passed (incl. X checks and documented edge cases) |
| Python golden cross-check | [python/golden_model.py](../python/golden_model.py), [gen_vectors.py](../python/gen_vectors.py), [compare.py](../python/compare.py) | `512/512` match; Python self-test passed (`256` round-trips, `256` adjacencies) |
| Formal proof | `SBY v0.71`, `abc pdr` | **PASS** (unbounded safety/functional/liveness proof) |
| Formal cover | `SBY v0.71`, `smtbmc yices` (depth `40`) | **PASS** (`3/3` cover statements reached at step `33`) |
| Pre-PnR gate-level sim | `Icarus Verilog 14.0` (`-DFUNCTIONAL -DUNIT_DELAY='#0.01'`) | `512/512` + properties + `7/7` protocol + `512/512` Python match |
| Post-route gate-level sim | `Icarus Verilog 14.0` (`-DFUNCTIONAL -DUNIT_DELAY='#0.01'`) | `512/512` + properties + `7/7` protocol + `512/512` Python match |

## Testbench Hardening (`tb_code_converter.v`)

- **Non-zero exit on failure**: Any mismatch, X/Z detection, latency variance, or timeout calls `$fatal(1, ...)` so `vvp` returns exit code `1`. Verified during Part 1 with a scratch testbench flipping expected B2G output for `0x5A`: `511 PASSED, 1 FAILED`, `EXIT CODE: 1`.
- **Bounded watchdog**: `wait_done_bounded` replaces bare `wait(Done == 1)` with a `64`-cycle timeout and checks for X on `Done` and `Data_out` on every clock cycle.
- **Single-conversion CLI mode**: Plusargs `+MODE=b2g|g2b` with `+VALUE=<hex>` or `+BIN=<binary>` run one conversion and check it against both the RTL and `python/golden_model.py` (invoked via `make convert`). Invalid inputs return a non-zero exit code.
- **Verilog-2001 compatibility**: Uses pure Verilog-2001 constructs (no SystemVerilog `logic`/`string`/`always_ff`) to remain compatible with older Ubuntu apt Icarus Verilog releases.
- **Port-level only**: Never reaches into internal hierarchical signals, so the exact same testbench runs unchanged on RTL, synthesized netlist, and post-route netlist.

## Property & Protocol Tests

- `gray_adjacency`: Over all `n = 0..255`, `popcount(G(n) ^ G((n+1) & 0xFF)) == 1`, using the RTL's own B2G outputs.
- `rtl_round_trip`: Feeds each RTL B2G output back into the RTL in G2B mode and verifies `G2B(B2G(n)) == n` for all `256` values.
- All `7` directed protocol tests are documented in [docs/protocol.md](protocol.md).

## Formal Verification (`formal/code_converter_formal.v`)

Yosys's native `read_verilog` does not bind hierarchical references across module boundaries (confirmed to emit `used but has no driver`). Minimal observation ports guarded by `` `ifdef FORMAL `` (`f_state`, `f_count_shadow`, `f_count`, `f_r2`) expose internal state to [formal/code_converter_formal.v](../formal/code_converter_formal.v) while compiling out completely during lint, simulation, and synthesis (verified: identical `176`-cell generic Yosys breakdown).

### Properties Proved (Unbounded via `abc pdr`)

Run via `make formal` using [formal/code_converter.sby](../formal/code_converter.sby):

1. **Functional correctness**: Whenever `Done` is high, `f_r2 == ref_convert(cap_in, cap_conv)` (`cap_in` latched in `LOAD_R1`, `cap_conv` latched in `MSB_XFER`, assuming `Convert` remains stable from after `MSB_XFER` until `DONE_ST`), `Data_out == ref_convert(...)` when `Start = 1`, and `Data_out == 8'h00` when `Start = 0`.
2. **FSM safety**: `f_state <= 4'd8` (always one of the 9 legal encodings).
3. **Counter mirror**: `f_count_shadow == f_count` in all reachable states.
4. **`Done` legality**: `Done == (f_state == DONE_ST)`.
5. **Inactive output safety**: `!Start → Data_out == 8'h00`.
6. **Bounded liveness**: While active without reset, `cyc <= 31` and `cyc == 31 → Done == 1`.

In Part 1, all `11` ABC PDR outputs proved unboundedly in `8 s` (outputs 2, 3, 10 in frame 2; output 1 in frame 11; output 0 in frame 14; output 6 in frame 22; outputs 4, 5, 7, 8, 9 converged at frame 11).

### Cover Properties (`smtbmc yices`, depth `40`)

All `3` cover properties were reached at **step `33`**:
- B2G `0x5A → 0x77` (`Done && Start && !cap_conv`)
- G2B `0x77 → 0x5A` (`Done && Start && cap_conv`)
- Mid-conversion `Start` drop reaching `Done` (`Done && !Start && saw_start_drop`)

## Mutation Checks (Part 1, scratch copies — not committed)

| Deliberate Bug | Formal (`abc pdr`) | Simulation (`tb_code_converter.v`) |
| :--- | :--- | :--- |
| `xor_out = R3 & R4` | FAIL (`rc=2`, 1 s) — functional assert at step 33 | FAIL (`rc=1`) — `bad output 0x08` |
| `count_shadow <= 3'd6` in `LOAD_R1` | FAIL (`rc=2`, 0 s) — counter mirror assert at step 4 | FAIL (`rc=1`) — `bad output 0x76` |
| `Done = 1'b1` in `XOR_XFER` | FAIL (`rc=2`, 0 s) — `Done` legality & latency asserts | FAIL (`rc=1`) — `b2g_latency: expected 6, got 3` |

## Gate-Level Simulation (`make gls`, `make gls_postroute`)

Both `build/synth_netlist.v` (pre-PnR) and `build/openroad/route.v` (post-route, without power pins) are simulated with `sky130_fd_sc_hd/verilog/primitives.v` and `sky130_fd_sc_hd.v` using `-DFUNCTIONAL -DUNIT_DELAY='#0.01'`. Using `#1` (1 ns per gate) exceeds the testbench's `#1` ns post-edge sampling point across 3–4 logic levels; `#0.01` (10 ps per gate) passes cleanly with the exact `31`-cycle latency and `512/512` Python match.

## CI Coverage (`.github/workflows/ci.yml`)

Triggered on `push` and `pull_request` for both `master` and `main`:

- **`lint`**: Ubuntu apt `verilator` → `make lint`
- **`simulate`**: Ubuntu apt `iverilog`, `python3` → `make test` + `make convert` smoke checks (`0x5A`, `0x77`)
- **`formal`**: `YosysHQ/setup-oss-cad-suite@v4` → `make formal`
- **`synthesize`**: Ubuntu apt `yosys` → generic synthesis (`read_verilog code_converter.v; synth -top Code_Converter; check -assert; stat`)

*Not in CI*: SKY130 synthesis, OpenROAD P&R, multi-corner STA, Magic DRC/GDS, Netgen LVS, and gate-level simulation require the PDK and large EDA binaries, so they are run locally.
