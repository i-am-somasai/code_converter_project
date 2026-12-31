IVERILOG  ?= iverilog
VVP       ?= vvp
VERILATOR ?= verilator
YOSYS     ?= yosys
SBY       ?= sby
PYTHON    ?= python3

BUILD_DIR := build
RTL       := code_converter.v
TB        := tb_code_converter.v
SIM_BIN   := $(BUILD_DIR)/sim.vvp
VCD_FILE  := $(BUILD_DIR)/dump.vcd
RTL_VEC   := $(BUILD_DIR)/rtl_vectors.csv
GOLD_VEC  := $(BUILD_DIR)/golden_vectors.csv

MODE  ?= b2g
VALUE ?= 0x5A
BIN   ?=

.PHONY: all lint sim vectors test formal convert clean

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
		$(VVP) $(SIM_BIN) +MODE=$(MODE) +BIN=$(BIN) +VCD=/dev/null; \
	else \
		PY_OUT="$$($(PYTHON) python/golden_model.py "$(MODE)" "$(VALUE)")" || exit 1; \
		echo "Python: $$PY_OUT"; \
		$(VVP) $(SIM_BIN) +MODE=$(MODE) +VALUE=$(VALUE) +VCD=/dev/null; \
	fi

clean:
	rm -rf $(BUILD_DIR) sim.vvp dump.vcd obj_dir
