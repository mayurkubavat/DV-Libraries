# std_uvm_probe: std_uvm_probe_pkg + std_uvm_probe_if build and verification suite.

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
PKG_SRC := sv/std_uvm_probe_pkg.sv sv/std_uvm_probe_if.sv
SVH_SRC := $(sort $(wildcard sv/*.svh))
ALL_SV  := $(PKG_SRC) $(SVH_SRC)

all: docs lint test

build: $(SIM_BIN)

$(SIM_BIN): $(ALL_SV) tests/test_std_uvm_probe.sv tests/uvm_dpi_verilator.cc
	@mkdir -p $(BUILD)
	verilator $(VFLAGS) --timescale 1ns/1ps --vpi +define+UVM_HDL_NO_DPI \
	  +incdir+$(UVM_HOME) +incdir+$(abspath sv) \
	  -CFLAGS -I$(UVM_HOME)/dpi $(UVM_SHIM) \
	  --Mdir $(BUILD)/obj_uvm --top-module tb_top \
	  $(UVM_HOME)/uvm_pkg.sv $(PKG_SRC) tests/test_std_uvm_probe.sv \
	  $(abspath tests/uvm_dpi_verilator.cc)

test: $(SIM_BIN)
	@mkdir -p $(BUILD)/logs
	$(SIM_BIN) +UVM_NO_RELNOTES +UVM_TESTNAME=std_uvm_probe_test > $(BUILD)/logs/uvm_run.log 2>&1
	grep -E "STD_UVM_PROBE|UVM TEST PASSED|UVM_(ERROR|FATAL) [^:]" $(BUILD)/logs/uvm_run.log
	grep -q "UVM TEST PASSED" $(BUILD)/logs/uvm_run.log

docs:
	@mkdir -p $(BUILD)
	python3 $(DV_TESTKIT)/tools/dv_docs.py --src $(ALL_SV) \
	  --contract $(ALL_SV) --out $(BUILD)/docs.md

lint:
	$(UVMCHECK) --library '$(UVM_HOME)/**' -I $(UVM_HOME) -I sv \
	  $(UVM_HOME)/uvm_pkg.sv $(PKG_SRC)

clean:
	rm -rf $(BUILD)

.PHONY: all build test docs lint clean
