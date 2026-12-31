# Architecture

[code_converter.v](../code_converter.v) contains three modules:

- `Code_Converter` — top-level structural wrapper connecting `Control_Unit` and `Data_Path`.
- `Control_Unit` — 9-state Moore FSM driving all datapath control enables and `Done`.
- `Data_Path` — registers `R1`, `R2`, `R3`, `R4`, 3-bit down-counter `count`, 1-bit priority multiplexer bus (`bus_1bit`), and XOR unit (`R3 ^ R4`).

*Note: Mermaid diagrams below are validated syntactically but **not rendered locally** (`mmdc` is not installed).*

## Block Diagram

```mermaid
flowchart LR
    subgraph TOP["Code_Converter"]
        direction LR
        subgraph CU["Control_Unit (9-state Moore FSM)"]
            FSM["state[3:0] (0..8)"]
            CS["count_shadow[2:0]"]
            FSM --- CS
        end
        subgraph DP["Data_Path"]
            R1["R1[7:0] (input latch)"]
            R2["R2[7:0] (result shift/index)"]
            R3["R3 (1-bit)"]
            R4["R4 (1-bit)"]
            CNT["count[2:0] (down counter)"]
            XOR["R3 ^ R4"]
            MUX["Priority Mux (bus_1bit)"]
            OGATE["Start ? R2 : 0"]

            R1 -- "R1[count]" --> MUX
            R2 -- "R2[count]" --> MUX
            R3 --> XOR
            R4 --> XOR
            XOR -- "R3_out & R4_out" --> MUX
            MUX --> R2
            MUX --> R3
            MUX --> R4
            CNT -. "bit index" .-> R1
            CNT -. "bit index" .-> R2
            R2 --> OGATE
        end
        CU -- "R1..R4 in/out, load_count, dec_count" --> DP
    end

    CLK["clk"] --> CU
    CLK --> DP
    RST["rst"] --> CU
    RST --> DP
    START["Start"] --> CU
    START --> OGATE
    CONV["Convert"] --> CU
    DIN["Data_in[7:0]"] --> R1
    OGATE --> DOUT["Data_out[7:0]"]
    CU --> DONE["Done"]
```

### Priority Multiplexer (`bus_1bit`)

Internal tri-state buses are replaced by an ASIC-safe priority multiplexer in `Data_Path`:

```verilog
assign bus_1bit = R1_out            ? R1[count] :
                  R2_out            ? R2[count] :
                  (R3_out & R4_out) ? (R3 ^ R4) :
                  1'b0;
```

## FSM State Diagram (`Control_Unit`)

State encodings (`localparam` in `Control_Unit`): `IDLE=0`, `LOAD_R1=1`, `MSB_XFER=2`, `R3_B2G=3`, `R3_G2B=4`, `DEC=5`, `R4_XFER=6`, `XOR_XFER=7`, `DONE_ST=8`. Async `rst=1` resets `state` to `IDLE` and both `count` and `count_shadow` to `3'd7`.

```mermaid
stateDiagram-v2
    [*] --> IDLE : rst = 1
    IDLE --> IDLE : !Start
    IDLE --> LOAD_R1 : Start
    LOAD_R1 --> MSB_XFER
    MSB_XFER --> R3_B2G : Convert == 0
    MSB_XFER --> R3_G2B : Convert == 1
    R3_B2G --> DEC
    R3_G2B --> DEC
    DEC --> R4_XFER
    R4_XFER --> XOR_XFER
    XOR_XFER --> DONE_ST : count_shadow == 0
    XOR_XFER --> R3_B2G : count_shadow != 0 && Convert == 0
    XOR_XFER --> R3_G2B : count_shadow != 0 && Convert == 1
    DONE_ST --> DONE_ST : Start
    DONE_ST --> IDLE : !Start
```

## Control Signals per State

All outputs default to `0` before the `case (state)` statement (including the `default:` branch added for lint cleanliness). Only asserted (`1`) signals are shown below:

| State | Encoding | Asserted Control Signals | Action |
| :--- | :---: | :--- | :--- |
| `IDLE` | `4'd0` | *(none)* | Wait for `Start = 1` |
| `LOAD_R1` | `4'd1` | `R1_in`, `load_count` | Latch `R1 <= Data_in`, set `count = count_shadow = 7` |
| `MSB_XFER` | `4'd2` | `R1_out`, `R2_in` | Copy `R2[7] <= R1[7]` |
| `R3_B2G` | `4'd3` | `R1_out`, `R3_in` | Load `R3 <= R1[count]` (Binary → Gray) |
| `R3_G2B` | `4'd4` | `R2_out`, `R3_in` | Load `R3 <= R2[count]` (Gray → Binary) |
| `DEC` | `4'd5` | `dec_count` | Decrement `count` and `count_shadow` by 1 |
| `R4_XFER` | `4'd6` | `R1_out`, `R4_in` | Load `R4 <= R1[count]` |
| `XOR_XFER` | `4'd7` | `R3_out`, `R4_out`, `R2_in` | Write `R2[count] <= R3 ^ R4` |
| `DONE_ST` | `4'd8` | `Done` | Hold `Done = 1` until `Start = 0` |
| `default` | `9..15` | *(none)* | Safe recovery (`next_state = IDLE`) |

## Port Table (`Code_Converter`)

| Port | Direction | Width | Description |
| :--- | :---: | :---: | :--- |
| `clk` | input | 1 | Rising-edge system clock (constrained at `100 MHz` / `10.0 ns` in [code_converter.sdc](../sdc/code_converter.sdc)) |
| `rst` | input | 1 | Active-high asynchronous reset |
| `Start` | input | 1 | Starts conversion from `IDLE`, gates `Data_out` (`Start ? R2 : 0`), and holds `DONE_ST` |
| `Convert` | input | 1 | `0` = Binary → Gray, `1` = Gray → Binary (sampled at `MSB_XFER` and every `XOR_XFER`) |
| `Data_in` | input | 8 | 8-bit input operand (latched in `LOAD_R1`) |
| `Data_out` | output | 8 | Converted output when `Start = 1` (final when `Done = 1`); `8'h00` when `Start = 0` |
| `Done` | output | 1 | High only in `DONE_ST` |

*Formal-only observation ports*: When compiled with ``-DFORMAL``, `code_converter.v` exposes `f_state[3:0]`, `f_count_shadow[2:0]`, `f_count[2:0]`, and `f_r2[7:0]` so [formal/code_converter_formal.v](../formal/code_converter_formal.v) can assert internal invariants without modifying the synthesized RTL. Without `-DFORMAL`, those ports do not exist.

## Parameters & Design Constants

The RTL has no module `parameter` overrides; `Control_Unit` uses `localparam` for the 9 state encodings (`4'd0`–`4'd8`) so they cannot be overridden from instantiation. Data width is fixed at 8 bits (`count` is 3 bits, `7..0`).
