# Binary-Gray Code Converter — RTL to GDSII

A complete **RTL-to-GDSII** ASIC design project implementing a bidirectional **Binary ↔ Gray Code Converter** using the open-source **SkyWater SKY130** PDK. The project walks through every stage of the digital VLSI physical design flow — from behavioral Verilog RTL, through logic synthesis, placement, routing, and timing closure, all the way to the final GDSII tape-out file ready for fabrication.

---

## Table of Contents

- [Project Motivation](#project-motivation)
- [Architecture Overview](#architecture-overview)
- [Folder Structure](#folder-structure)
- [File Descriptions](#file-descriptions)
- [Tools Required](#tools-required)
- [Getting Started](#getting-started)
  - [1. Install Prerequisites](#1-install-prerequisites)
  - [2. Functional Simulation](#2-functional-simulation)
  - [3. Running the Full RTL-to-GDSII Flow](#3-running-the-full-rtl-to-gdsii-flow)
- [Design Flow Stages](#design-flow-stages)
- [License](#license)

---

## Project Motivation

Converting between **Binary** and **Gray code** is a fundamental operation in digital systems — it is used extensively in error-resistant data transmission, ADC/DAC encoders, rotary encoders, and FIFO pointer synchronization across clock domains. Gray code has the unique property that only **one bit changes** between any two consecutive values, which eliminates multi-bit glitches during transitions.

This project goes beyond just writing the Verilog. The primary intention is to demonstrate a **complete, industry-standard ASIC physical design flow** using entirely open-source EDA tools and the SkyWater foundry's 130nm PDK. It serves as a practical reference for students and engineers learning the RTL-to-GDSII process, covering:

- **FSM-based RTL design** using a proper Control Unit + Data Path (DPU) architecture
- **Exhaustive functional verification** (100% input coverage)
- **Logic synthesis** targeting real standard cells
- **Floorplanning, placement, CTS, and routing** using physical design best practices
- **Static timing analysis, DRC, LVS,** and final **GDSII generation**

---

## Architecture Overview

The design uses a **Data Path Unit (DPU)** methodology with two separate modules:

| Module | Role |
|--------|------|
| **Control_Unit** | Moore FSM that generates control signals (`R1_in`, `R1_out`, `R2_in`, `R2_out`, `R3_in`, `R3_out`, `R4_in`, `R4_out`, `load_count`, `dec_count`, `Done`) based on the current state. |
| **Data_Path** | Contains four registers (R1, R2 — 8-bit; R3, R4 — 1-bit), a priority multiplexer interconnect bus, an XOR gate, and a 3-bit down counter. Performs bit-by-bit conversion using the control signals. |

**Conversion algorithms:**
- **Binary → Gray:** `G[i] = B[i] XOR B[i+1]`, MSB is copied directly.
- **Gray → Binary:** `B[i] = G[i] XOR B[i+1]`, MSB is copied directly.

---

## Folder Structure

```
Binary-Gray-Code-Converter-RTL2GDSII/
├── code_converter.v           # RTL design (top module + Data_Path + Control_Unit)
├── tb_code_converter.v        # Exhaustive testbench (512 test vectors)
├── config.json                # OpenLane configuration for automated flow
├── install_eda.sh             # One-click EDA tool installer (Docker + OpenLane)
├── .gitignore                 # Excludes simulation artifacts and run outputs
├── README.md                  # This file
│
├── sdc/
│   └── code_converter.sdc    # Synopsys Design Constraints (timing)
│
└── scripts/
    ├── 1_functional_verification.sh   # Stage 1  — Simulate with Icarus Verilog
    ├── 2_logic_synthesis.ys           # Stage 2  — Synthesize with Yosys
    ├── 3_dft_insertion.tcl            # Stage 3  — DFT scan chain insertion
    ├── 4_formal_verification.sby      # Stage 4  — Formal proof with SymbiYosys
    ├── 5_floorplanning.tcl            # Stage 5  — Floorplan with OpenROAD
    ├── 6_power_planning.tcl           # Stage 6  — PDN generation
    ├── 7_placement.tcl                # Stage 7  — Global + Detailed placement
    ├── 8_cts.tcl                      # Stage 8  — Clock Tree Synthesis
    ├── 9_routing.tcl                  # Stage 9  — Global + Detailed routing
    ├── 10_physical_verification.sh    # Stage 10 — DRC (Magic) + LVS (Netgen)
    ├── 11_sta.tcl                     # Stage 11 — Static Timing Analysis
    ├── 12_signoff_checks.tcl          # Stage 12 — Area, power, antenna checks
    └── 13_gds_generation.tcl          # Stage 13 — Final GDSII tape-out
```

---

## File Descriptions

### RTL & Testbench

| File | Description |
|------|-------------|
| `code_converter.v` | The synthesizable Verilog RTL. Contains three modules: the top-level **Code_Converter** wrapper, the **Data_Path** (registers, mux, XOR, counter), and the **Control_Unit** (Moore FSM with 9 states). Uses ASIC-safe coding practices — no internal tri-states, `localparam` for FSM states, fully-driven outputs. |
| `tb_code_converter.v` | Self-checking testbench that exhaustively verifies **all 256 Binary→Gray** and **all 256 Gray→Binary** conversions (512 total test vectors) achieving 100% functional coverage. Reports individual failures and a final pass/fail summary. |

### Configuration & Setup

| File | Description |
|------|-------------|
| `config.json` | OpenLane flow configuration — defines the design name (`Code_Converter`), clock port/period (100 MHz), core utilization (50%), placement density, power nets (VDD/VSS), and synthesis strategy. |
| `install_eda.sh` | Automated installation script that sets up Docker, clones the OpenLane repository, and builds the Docker image containing all required EDA tools (Yosys, OpenROAD, Magic, Netgen, etc.). |
| `sdc/code_converter.sdc` | Synopsys Design Constraints file. Defines the 100 MHz clock with 1 ns uncertainty, input/output delays, driving cell strength (`sky130_fd_sc_hd__inv_2`), output load capacitance, and maximum transition/capacitance limits. |

### Physical Design Flow Scripts (`scripts/`)

| # | Script | Tool | Purpose |
|---|--------|------|---------|
| 1 | `1_functional_verification.sh` | Icarus Verilog | Compiles and simulates the RTL + testbench, generates VCD waveform dump for GTKWave. |
| 2 | `2_logic_synthesis.ys` | Yosys | Converts behavioral RTL into a gate-level netlist mapped to SKY130 standard cells. Performs FSM extraction, technology mapping, and cell-library binding. |
| 3 | `3_dft_insertion.tcl` | OpenROAD / DFT Compiler | Conceptual scan-chain insertion for post-fabrication manufacturing test. Defines scan clock, scan enable, scan-in/scan-out ports. |
| 4 | `4_formal_verification.sby` | SymbiYosys | Configures a formal proof (unbounded) using the Yices SMT solver to mathematically verify design properties up to a depth of 20 cycles. |
| 5 | `5_floorplanning.tcl` | OpenROAD | Initializes the 100×100 µm die area, defines core boundaries, places I/O pins, and inserts endcap/tap cells to prevent latch-up. |
| 6 | `6_power_planning.tcl` | OpenROAD | Generates the Power Delivery Network (PDN) — VDD/VSS stripes and rings that distribute power uniformly across the chip. |
| 7 | `7_placement.tcl` | OpenROAD | Performs global placement (wirelength optimization), design repair (buffer insertion for slew/cap violations), and detailed placement (row legalization). |
| 8 | `8_cts.tcl` | OpenROAD (TritonCTS) | Synthesizes a balanced clock tree using clock buffers (`clkbuf_1/2/4`) to deliver the clock with minimum skew to all flip-flops. |
| 9 | `9_routing.tcl` | OpenROAD (TritonRoute) | Global routing (congestion-aware) followed by detailed physical metal routing across layers met1–met5. Extracts parasitic RC (SPEF). |
| 10 | `10_physical_verification.sh` | Magic + Netgen | Runs DRC (Design Rule Check) via Magic to verify foundry manufacturing rules, and LVS (Layout vs. Schematic) via Netgen to ensure layout matches the netlist. |
| 11 | `11_sta.tcl` | OpenSTA | Performs signoff Static Timing Analysis — checks setup time, hold time, max slew, max capacitance, and max fanout violations using extracted parasitics. |
| 12 | `12_signoff_checks.tcl` | OpenROAD | Generates final signoff reports: die area, core utilization, power consumption (dynamic + leakage), floating nets, and antenna violations. |
| 13 | `13_gds_generation.tcl` | Magic | Streams the final routed DEF layout into **GDSII** binary format — the tape-out file sent to the semiconductor foundry for chip fabrication. |

---

## Tools Required

All tools are **open-source** and can be installed automatically using the provided `install_eda.sh` script.

| Tool | Version | Purpose |
|------|---------|---------|
| [Icarus Verilog](http://iverilog.icarus.com/) | ≥ 11.0 | RTL simulation |
| [GTKWave](http://gtkwave.sourceforge.net/) | ≥ 3.3 | Waveform viewer |
| [Yosys](https://github.com/YosysHQ/yosys) | ≥ 0.23 | Logic synthesis |
| [SymbiYosys](https://github.com/YosysHQ/sby) | Latest | Formal verification |
| [OpenROAD](https://github.com/The-OpenROAD-Project/OpenROAD) | Latest | Floorplan, placement, CTS, routing |
| [OpenSTA](https://github.com/The-OpenROAD-Project/OpenSTA) | Latest | Static timing analysis |
| [Magic](http://opencircuitdesign.com/magic/) | ≥ 8.3 | DRC + GDSII generation |
| [Netgen](http://opencircuitdesign.com/netgen/) | ≥ 1.5 | Layout vs. Schematic (LVS) |
| [OpenLane](https://github.com/The-OpenROAD-Project/OpenLane) | Latest | Automated RTL-to-GDSII wrapper |
| [Docker](https://www.docker.com/) | Latest | Container runtime for OpenLane |
| [SkyWater SKY130 PDK](https://github.com/google/skywater-pdk) | Latest | 130nm process design kit |

---

## Getting Started

### 1. Install Prerequisites

```bash
# Clone this repository
git clone https://github.com/i-am-somasai/Binary-Gray-Code-Converter-RTL2GDSII.git
cd Binary-Gray-Code-Converter-RTL2GDSII

# Install Docker + OpenLane + SKY130 PDK (one-time setup)
chmod +x install_eda.sh
./install_eda.sh

# For simulation only (without the full ASIC flow):
sudo apt install iverilog gtkwave
```

### 2. Functional Simulation

```bash
# Compile and run the exhaustive testbench
iverilog -o sim.vvp code_converter.v tb_code_converter.v
vvp sim.vvp

# Expected output:
# [B2G] Results: 256 PASSED, 0 FAILED out of 256
# [G2B] Results: 256 PASSED, 0 FAILED out of 256
#    TOTAL: 512 PASSED, 0 FAILED out of 512

# View waveforms
gtkwave dump.vcd
```

### 3. Running the Full RTL-to-GDSII Flow

#### Option A: Automated (OpenLane)
```bash
cd ~/OpenLane
make mount
# Inside the Docker container:
./flow.tcl -design /path/to/Binary-Gray-Code-Converter-RTL2GDSII
```

#### Option B: Step-by-Step (Manual)
```bash
cd scripts/

# Stage 1 — Functional Verification
bash 1_functional_verification.sh

# Stage 2 — Logic Synthesis
yosys 2_logic_synthesis.ys

# Stage 3–13 — Physical Design (requires OpenROAD, Magic, etc.)
# Each script is run with its respective tool, for example:
openroad 5_floorplanning.tcl
openroad 6_power_planning.tcl
openroad 7_placement.tcl
openroad 8_cts.tcl
openroad 9_routing.tcl
bash 10_physical_verification.sh
sta 11_sta.tcl
openroad 12_signoff_checks.tcl
magic -dnull -noconsole 13_gds_generation.tcl
```

---

## Design Flow Stages

```
 ┌─────────────────────────┐
 │   Verilog RTL Design    │  ← code_converter.v
 └───────────┬─────────────┘
             ▼
 ┌─────────────────────────┐
 │ Functional Verification │  ← tb_code_converter.v + Icarus Verilog
 └───────────┬─────────────┘
             ▼
 ┌─────────────────────────┐
 │    Logic Synthesis      │  ← Yosys + SKY130 standard cells
 └───────────┬─────────────┘
             ▼
 ┌─────────────────────────┐
 │    DFT Insertion        │  ← Scan chain for manufacturing test
 └───────────┬─────────────┘
             ▼
 ┌─────────────────────────┐
 │  Formal Verification    │  ← SymbiYosys + Yices SMT solver
 └───────────┬─────────────┘
             ▼
 ┌─────────────────────────┐
 │     Floorplanning       │  ← Die area, I/O pins, tap cells
 └───────────┬─────────────┘
             ▼
 ┌─────────────────────────┐
 │    Power Planning       │  ← VDD/VSS stripes and rings
 └───────────┬─────────────┘
             ▼
 ┌─────────────────────────┐
 │      Placement          │  ← Global + Detailed cell placement
 └───────────┬─────────────┘
             ▼
 ┌─────────────────────────┐
 │ Clock Tree Synthesis    │  ← Balanced H-tree with clock buffers
 └───────────┬─────────────┘
             ▼
 ┌─────────────────────────┐
 │       Routing           │  ← Metal layer wiring (met1–met5)
 └───────────┬─────────────┘
             ▼
 ┌─────────────────────────┐
 │ Physical Verification   │  ← DRC (Magic) + LVS (Netgen)
 └───────────┬─────────────┘
             ▼
 ┌─────────────────────────┐
 │  Static Timing Analysis │  ← Setup/Hold checks with parasitics
 └───────────┬─────────────┘
             ▼
 ┌─────────────────────────┐
 │    Signoff Checks       │  ← Area, power, antenna reports
 └───────────┬─────────────┘
             ▼
 ┌─────────────────────────┐
 │   GDSII Generation      │  ← Final tape-out file for foundry
 └───────────┴─────────────┘
```

---

## License

This project is open-source and available for educational use.

---

> **Built with ❤️ using fully open-source EDA tools and the SkyWater SKY130 PDK.**
