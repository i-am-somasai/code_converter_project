IVERILOG  ?= iverilog
VVP       ?= vvp
VERILATOR ?= verilator
YOSYS     ?= yosys
OPENROAD  ?= openroad
SBY       ?= sby
PYTHON    ?= python3
MAGIC     ?= magic
NETGEN    ?= netgen

PDK_DIR   ?= $(shell ls -d $(HOME)/.volare/volare/sky130/versions/*/sky130A 2>/dev/null | sort | tail -n 1)
PDK_VERILOG := $(PDK_DIR)/libs.ref/sky130_fd_sc_hd/verilog

BUILD_DIR := build
RTL       := code_converter.v
TB        := tb_code_converter.v
SIM_BIN   := $(BUILD_DIR)/sim.vvp
VCD_FILE  := $(BUILD_DIR)/dump.vcd
RTL_VEC   := $(BUILD_DIR)/rtl_vectors.csv
GOLD_VEC  := $(BUILD_DIR)/golden_vectors.csv
SYNTH_NET := $(BUILD_DIR)/synth_netlist.v
ROUTE_NET := $(BUILD_DIR)/openroad/route.v

MODE  ?= b2g
VALUE ?= 0x5A
BIN   ?=

.PHONY: all lint sim vectors test formal convert synth gls pnr sta gls_postroute signoff gds render clean

all: lint test

# Waiver: -Wno-DECLFILENAME because the top module Code_Converter intentionally
# lives in code_converter.v to preserve existing repository paths and scripts.
lint:
	$(VERILATOR) --lint-only -Wall -Wno-DECLFILENAME --top-module Code_Converter $(RTL)

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(SIM_BIN): $(RTL) $(TB) | $(BUILD_DIR)
	$(IVERILOG) -Wall -o $(SIM_BIN) $(RTL) $(TB)

sim: $(SIM_BIN)
	$(VVP) $(SIM_BIN) +VCD=$(VCD_FILE) +VEC=$(RTL_VEC)

vectors: sim
	$(PYTHON) python/gen_vectors.py $(GOLD_VEC)
	$(PYTHON) python/compare.py $(GOLD_VEC) $(RTL_VEC)

test: vectors
	$(PYTHON) python/golden_model.py --self-test

formal: | $(BUILD_DIR)
	$(SBY) -f -d $(BUILD_DIR)/formal_prove formal/code_converter.sby prove
	$(SBY) -f -d $(BUILD_DIR)/formal_cover formal/code_converter.sby cover

convert: $(SIM_BIN)
	@if [ -n "$(BIN)" ]; then \
		PY_OUT="$$($(PYTHON) python/golden_model.py "$(MODE)" "0b$(BIN)")" || exit 1; \
		echo "Python: $$PY_OUT"; \
		$(VVP) $(SIM_BIN) +MODE=$(MODE) +BIN=$(BIN) +NOVCD; \
	else \
		PY_OUT="$$($(PYTHON) python/golden_model.py "$(MODE)" "$(VALUE)")" || exit 1; \
		echo "Python: $$PY_OUT"; \
		$(VVP) $(SIM_BIN) +MODE=$(MODE) +VALUE=$(VALUE) +NOVCD; \
	fi

synth: | $(BUILD_DIR)
	$(YOSYS) -c flow/synth.tcl

# Gate-level simulation uses -DUNIT_DELAY=#0.01 (10 ps) because #1 (1 ns)
# across 3-4 logic levels exceeds the testbench's #1 ns post-edge sampling point.
gls: synth vectors
	$(IVERILOG) -DFUNCTIONAL -DUNIT_DELAY='#0.01' -o $(BUILD_DIR)/gls_synth.vvp \
		$(PDK_VERILOG)/primitives.v $(PDK_VERILOG)/sky130_fd_sc_hd.v \
		$(SYNTH_NET) $(TB)
	$(VVP) $(BUILD_DIR)/gls_synth.vvp +NOVCD +VEC=$(BUILD_DIR)/gls_synth_vectors.csv
	$(PYTHON) python/compare.py $(GOLD_VEC) $(BUILD_DIR)/gls_synth_vectors.csv

pnr: synth
	$(OPENROAD) -no_splash -exit flow/openroad_flow.tcl

sta: pnr
	$(OPENROAD) -no_splash -exit flow/sta_corners.tcl > reports/sta_corners.rpt 2>&1
	@cat reports/sta_summary.txt 2>/dev/null || grep -E "CORNER:|data arrival time|slack \(" reports/sta_corners.rpt

gls_postroute: pnr vectors
	$(IVERILOG) -DFUNCTIONAL -DUNIT_DELAY='#0.01' -o $(BUILD_DIR)/gls_postroute.vvp \
		$(PDK_VERILOG)/primitives.v $(PDK_VERILOG)/sky130_fd_sc_hd.v \
		$(ROUTE_NET) $(TB)
	$(VVP) $(BUILD_DIR)/gls_postroute.vvp +NOVCD +VEC=$(BUILD_DIR)/gls_postroute_vectors.csv
	$(PYTHON) python/compare.py $(GOLD_VEC) $(BUILD_DIR)/gls_postroute_vectors.csv

signoff:
	bash flow/gds_lvs.sh

gds: signoff

render:
	@test -f build/magic/Code_Converter.gds || { echo "ERROR: Run 'make signoff' first." >&2; exit 1; }
	PDK_ROOT="$$(dirname "$(PDK_DIR)")" PDK_DIR="$(PDK_DIR)" DESIGN_NAME="Code_Converter" \
	GDS_IN="build/magic/Code_Converter.gds" OUT_SVG="reports/layout.svg" \
	$(MAGIC) -noconsole -dnull -rcfile "$(PDK_DIR)/libs.tech/magic/sky130A.magicrc" flow/render_layout.tcl

clean:
	rm -rf $(BUILD_DIR) sim.vvp dump.vcd obj_dir
