# Handshake Protocol & Timing

## Validity Rules

- **`Start` high in `IDLE`**: Initiates a conversion on the next rising clock edge (`IDLE → LOAD_R1`).
- **`Data_in`**: Latched into `R1` on the edge leaving `LOAD_R1` (1 cycle after `Start` is sampled in `IDLE`). Changes to `Data_in` after `LOAD_R1` do not affect the result.
- **`Convert`**: Must be held stable from `MSB_XFER` until `DONE_ST`, because the FSM samples `Convert` in `MSB_XFER` and again in every `XOR_XFER` (7 times for bits `6..0`).
- **`Data_out`**: Driven combinationally as `Start ? R2 : 8'h00`. It is meaningful only while `Start = 1`, and final only when `Done = 1`.
- **`Done`**: High strictly in `DONE_ST`. Holds high as long as `Start = 1`, and clears to `0` on the rising edge after `Start` drops to `0` (`DONE_ST → IDLE`).

## Measured Latency

Both Binary → Gray (`Convert = 0`) and Gray → Binary (`Convert = 1`) have a **constant 31-cycle latency**, measured from the posedge that samples `Start = 1` in `IDLE` to the posedge that enters `DONE_ST` (`Done = 1`):

| Segment | Cycles |
| :--- | :---: |
| `IDLE → LOAD_R1` | 1 |
| `LOAD_R1 → MSB_XFER` (latch `Data_in`, reset `count = 7`) | 1 |
| `MSB_XFER → R3_*` (copy MSB `R2[7]`) | 1 |
| 7 bit iterations (`count = 7..1` → `6..0`, 4 states each: `R3_*`, `DEC`, `R4_XFER`, `XOR_XFER`) | 28 |
| **Total (`IDLE` w/ `Start=1` → `Done=1`)** | **`31`** |

This exact `31`-cycle latency is verified across all 512 exhaustive RTL tests, pre-PnR GLS, post-route GLS, and formally proved by `abc pdr`.

## Sequence Diagram (Normal Conversion)

*Note: Mermaid diagram is **not rendered locally** (`mmdc` is not installed).*

```mermaid
sequenceDiagram
    participant Host
    participant DUT as Code_Converter
    Host->>DUT: rst = 1 (async reset)
    DUT-->>Host: Done = 0, Data_out = 0x00
    Host->>DUT: rst = 0, Data_in = 0x5A, Convert = 0, Start = 1
    Note over DUT: Cycle 1: IDLE -> LOAD_R1
    Note over DUT: Cycle 2: LOAD_R1 -> MSB_XFER (R1 <= 0x5A)
    Note over DUT: Cycle 3: MSB_XFER -> R3_B2G (R2[7] <= 0)
    Note over DUT: Cycles 4..31: 7 x (R3_B2G, DEC, R4_XFER, XOR_XFER)
    DUT-->>Host: Cycle 31: Done = 1, Data_out = 0x77 (held while Start = 1)
    Host->>DUT: Start = 0
    DUT-->>Host: Next cycle: Done = 0, Data_out = 0x00 (returns to IDLE)
```

## Representative Waveform (ASCII, `0x5A` → `0x77`, 10 ns clock)

```text
Cycle  :  0   1   2   3   4   5   6   7  ... 30  31  32  33
clk    : _|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|..._|‾|_|‾|_|‾|_|‾|_
Start  : ____/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾...‾‾‾‾‾‾‾‾‾\________
Data_in: [0x5A-----------------------------------------------]
Convert: [0 (B2G)--------------------------------------------]
state  : IDL LD1 MSB R3B DEC R4X XOR R3B ... XOR DON DON IDL
count  :  7   7   7   7   6   6   6   6  ...  0   0   0   0
Done   : ________________________________...____/‾‾‾‾‾‾‾\____
Data_out: 00  00  00  00  00  00  00  40 ... 76  77  77  00
                                                 ^final  ^cleared
```

*(Note: `Data_out` shows live `R2` while `Start = 1` — MSB `0` is written at `MSB_XFER`, bit 6 `1` at cycle 7 → `0x40`, down to bit 0 at cycle 31 → `0x77`. Dropping `Start` immediately drives `Data_out` to `0x00`; `Done` drops on the next rising clock edge.)*

## Edge-Case Behaviour (Verified in `tb_code_converter.v`)

| Test Name | Scenario | Observed & Verified Behaviour |
| :--- | :--- | :--- |
| `no_x_after_reset` | After async `rst = 1` release with `Start = 0` | `Done = 0`, `Data_out = 0x00`, zero X/Z |
| `done_low_after_start_drops` | Hold `Start = 1` for 3 extra cycles after `Done = 1`, then drop `Start = 0` | `Done` holds `1` while `Start = 1` and drops `1` cycle after `Start = 0` |
| `back_to_back_with_start_low` | Convert `0x5A` (B2G), drop `Start = 0` for 1 cycle, start `0x77` (G2B) | 1-cycle gap clears `Done` (`DONE_ST → IDLE`); both conversions pass (`0x77`, `0x5A`) |
| `data_in_changed_after_start` | Drive `0x3C`, wait 3 cycles (past `LOAD_R1`), flip `Data_in` to `0xC3` | Output unaffected (`0x22` = `bin_to_gray(0x3C)`) |
| `reset_mid_conversion` | Assert `rst = 1` after 10 cycles of `0xF0` B2G | `Done = 0` and `Data_out = 0x00` immediately; subsequent `0xA5` B2G returns `0xf7` |
| `start_dropped_mid_conversion` *(documented)* | Drop `Start = 0` after 10 cycles | `Data_out` drops to `0x00` immediately; FSM finishes to a 1-cycle `Done = 1` pulse 21 cycles later, then returns to `IDLE` |
| `convert_toggled_mid_conversion` *(documented)* | Toggle `Convert` after 10 cycles on `IN = 0xA5` (pure B2G `0xf7`, pure G2B `0xc6`) | B2G→G2B produces `0xf9`; G2B→B2G produces `0xd7` (mixes bit steps; `Convert` must be held stable) |
