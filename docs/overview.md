# Overview & Algorithms

## Conversion Equations (8-bit)

Both modes copy the MSB directly and iterate from bit `6` down to bit `0`:

- **Binary → Gray (`Convert = 0`)**:
  - `G[7] = B[7]`
  - `G[i] = B[i] ^ B[i+1]` for `i = 6..0` (equivalently `G = B ^ (B >> 1)`)
- **Gray → Binary (`Convert = 1`)**:
  - `B[7] = G[7]`
  - `B[i] = G[i] ^ B[i+1]` for `i = 6..0` (each decoded binary bit feeds the next lower bit)

> Note: Gray-to-binary already exists in [code_converter.v](../code_converter.v) when `Convert = 1`.

## Worked 8-bit Examples

### Binary → Gray: `0x5A` (`01011010`) → `0x77` (`01110111`)

| Bit `i` | Input `B[i]` | Neighbor `B[i+1]` | Operation | Output `G[i]` |
| :---: | :---: | :---: | :--- | :---: |
| 7 | `0` | — | copy MSB | **`0`** |
| 6 | `1` | `B[7] = 0` | `1 ^ 0` | **`1`** |
| 5 | `0` | `B[6] = 1` | `0 ^ 1` | **`1`** |
| 4 | `1` | `B[5] = 0` | `1 ^ 0` | **`1`** |
| 3 | `1` | `B[4] = 1` | `1 ^ 1` | **`0`** |
| 2 | `0` | `B[3] = 1` | `0 ^ 1` | **`1`** |
| 1 | `1` | `B[2] = 0` | `1 ^ 0` | **`1`** |
| 0 | `0` | `B[1] = 1` | `0 ^ 1` | **`1`** |

Result: `G = 01110111 = 0x77`.

### Gray → Binary: `0x77` (`01110111`) → `0x5A` (`01011010`)

| Bit `i` | Input `G[i]` | Previous Output `B[i+1]` | Operation | Output `B[i]` |
| :---: | :---: | :---: | :--- | :---: |
| 7 | `0` | — | copy MSB | **`0`** |
| 6 | `1` | `B[7] = 0` | `1 ^ 0` | **`1`** |
| 5 | `1` | `B[6] = 1` | `1 ^ 1` | **`0`** |
| 4 | `1` | `B[5] = 0` | `1 ^ 0` | **`1`** |
| 3 | `0` | `B[4] = 1` | `0 ^ 1` | **`1`** |
| 2 | `1` | `B[3] = 1` | `1 ^ 1` | **`0`** |
| 1 | `1` | `B[2] = 0` | `1 ^ 0` | **`1`** |
| 0 | `1` | `B[1] = 1` | `1 ^ 1` | **`0`** |

Result: `B = 01011010 = 0x5A` (exact round-trip).

## 4-bit Gray Code Reference Table

| Decimal | Binary | Gray | Bit Changed from Previous |
| :---: | :---: | :---: | :---: |
| 0 | `0000` | `0000` | bit 3 (from 15) |
| 1 | `0001` | `0001` | bit 0 |
| 2 | `0010` | `0011` | bit 1 |
| 3 | `0011` | `0010` | bit 0 |
| 4 | `0100` | `0110` | bit 2 |
| 5 | `0101` | `0111` | bit 0 |
| 6 | `0110` | `0101` | bit 1 |
| 7 | `0111` | `0100` | bit 0 |
| 8 | `1000` | `1100` | bit 3 |
| 9 | `1001` | `1101` | bit 0 |
| 10 | `1010` | `1111` | bit 1 |
| 11 | `1011` | `1110` | bit 0 |
| 12 | `1100` | `1010` | bit 2 |
| 13 | `1101` | `1011` | bit 0 |
| 14 | `1110` | `1001` | bit 1 |
| 15 | `1111` | `1000` | bit 0 |

## Why This Design Is Bit-Serial (Honest Tradeoff)

A combinational 8-bit converter needs only 7 XOR gates per direction (`G = B ^ (B >> 1)`). Synthesized with the same `Yosys 0.71+77` and `sky130_fd_sc_hd__tt_025C_1v80.lib` library, a bidirectional combinational reference (`Convert ? bin : gray`) compares with this FSM design as follows:

| Implementation | Cells | Flip-Flops | Area (`µm²`) | Latency |
| :--- | :---: | :---: | :---: | :---: |
| Combinational 8-bit B2G/G2B (scratch Yosys check) | `20` | `0` | `180.173` | 0 cycles (combinational) |
| Bit-serial `Code_Converter` FSM (this repo, [synth_stats.txt](../reports/synth_stats.txt)) | `164` | `28` | `1487.677` | `31` cycles |

This repository is intentionally structured as a **Control Unit + Data Path (DPU) FSM exercise** — demonstrating handshake control, datapath sequencing, formal invariants, and a full SKY130 RTL-to-GDSII flow — rather than an area- or latency-optimal code converter.
