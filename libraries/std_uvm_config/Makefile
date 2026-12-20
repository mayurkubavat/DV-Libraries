# std_uvm_config: std_uvm_plusarg_pkg + std_uvm_config_pkg build and verification suite.

VFLAGS := --binary -j 8 -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD --timing \
          -CFLAGS -std=c++20 -MAKEFLAGS CFG_CXXFLAGS_PCH_I=-include

ifeq ($(shell uname -s),Darwin)
VFLAGS   += -MAKEFLAGS CFG_GCH_IF_CLANG=
UVM_SHIM  = -CFLAGS -I$(abspath $(DV_TESTKIT)/mk/macos)
endif

BUILD      ?= build
UVM_HOME   ?= $(HOME)/Tools/uvm-core/src
DV_TESTKIT ?= ../dv_testkit
UVMCHECK   ?= $(HOME)/Tools/bin/uvmcheck

SIM_BIN := $(BUILD)/obj_uvm/Vtb_top
PKG_SRC := sv/std_uvm_plusarg_pkg.sv sv/std_uvm_config_pkg.sv
SVH_SRC := $(wildcard sv/*.svh)

build: $(SIM_BIN)

$(SIM_BIN): $(PKG_SRC) $(SVH_SRC) tests/test_std_uvm_config.sv tests/uvm_dpi_verilator.cc
	@mkdir -p $(BUILD)
	verilator $(VFLAGS) --vpi +define+UVM_HDL_NO_DPI \
	  +incdir+$(UVM_HOME) +incdir+$(abspath sv) \
	  -CFLAGS -I$(UVM_HOME)/dpi $(UVM_SHIM) \
	  --Mdir $(BUILD)/obj_uvm --top-module tb_top \
	  $(UVM_HOME)/uvm_pkg.sv $(PKG_SRC) tests/test_std_uvm_config.sv \
	  $(abspath tests/uvm_dpi_verilator.cc)

test: $(SIM_BIN)
	bash tests/run_tests.sh $(SIM_BIN) $(BUILD)

docs:
	@mkdir -p $(BUILD)
	python3 $(DV_TESTKIT)/tools/dv_docs.py --src $(PKG_SRC) $(SVH_SRC) \
	  --contract $(PKG_SRC) $(SVH_SRC) --out $(BUILD)/docs.md

lint:
	$(UVMCHECK) --library '$(UVM_HOME)/**' -I $(UVM_HOME) -I sv \
	  $(UVM_HOME)/uvm_pkg.sv $(PKG_SRC)

clean:
	rm -rf $(BUILD)

.PHONY: build test docs lint clean
