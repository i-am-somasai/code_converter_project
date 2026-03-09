#!/bin/bash
# -----------------------------------------------------------------------------
# Stage: Functional Verification
# Tool: Icarus Verilog (iverilog) & vvp
# -----------------------------------------------------------------------------

echo "Starting Functional Verification..."

# Compile the Verilog RTL and Testbench
iverilog -o sim.vvp ../code_converter.v ../tb_code_converter.v

# Execute the simulation
vvp sim.vvp

echo "Simulation completed. Check dump.vcd for waveforms in GTKWave."
