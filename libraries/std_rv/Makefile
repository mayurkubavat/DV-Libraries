# std_rv: std_rv_pkg + std_rv_if build and verification suite.

VFLAGS := --binary -j 8 -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD --timing \
          -CFLAGS -std=c++20 -MAKEFLAGS CFG_CXXFLAGS_PCH_I=-include

ifeq ($(shell uname -s),Darwin)
VFLAGS   += -MAKEFLAGS CFG_GCH_IF_CLANG=
UVM_SHIM  = -CFLAGS -I$(abspath $(DV_TESTKIT)/mk/macos)
endif

BUILD          ?= build
UVM_HOME       ?= $(HOME)/Tools/uvm-core/src
DV_TESTKIT     ?= ../dv_testkit
STD_UVM_CONFIG ?= ../std_uvm_config
STD_UVM        ?= ../std_uvm
UVMCHECK       ?= $(HOME)/Tools/bin/uvmcheck

SIM_BIN     := $(BUILD)/obj_uvm/Vtb_top
CFG_SRC     := $(STD_UVM_CONFIG)/sv/std_uvm_plusarg_pkg.sv \
               $(STD_UVM_CONFIG)/sv/std_uvm_config_pkg.sv
CFG_SVH     := $(sort $(wildcard $(STD_UVM_CONFIG)/sv/*.svh))
STD_UVM_SRC := $(STD_UVM)/sv/std_uvm_pkg.sv
STD_UVM_SVH := $(sort $(wildcard $(STD_UVM)/sv/*.svh))
PKG_SRC     := sv/std_rv_if.sv sv/std_rv_pkg.sv
SVH_SRC     := $(sort $(wildcard sv/*.svh))
ALL_SV      := $(PKG_SRC) $(SVH_SRC)

all: docs lint test

build: $(SIM_BIN)

$(SIM_BIN): $(CFG_SRC) $(CFG_SVH) $(STD_UVM_SRC) $(STD_UVM_SVH) $(ALL_SV) tests/test_std_rv.sv tests/uvm_dpi_verilator.cc
	@mkdir -p $(BUILD)
	verilator $(VFLAGS) --timescale 1ns/1ps --vpi +define+UVM_HDL_NO_DPI \
	  +incdir+$(UVM_HOME) +incdir+$(abspath $(STD_UVM_CONFIG)/sv) \
	  +incdir+$(abspath $(STD_UVM)/sv) +incdir+$(abspath sv) \
	  -CFLAGS -I$(UVM_HOME)/dpi $(UVM_SHIM) \
	  --Mdir $(BUILD)/obj_uvm --top-module tb_top \
	  $(UVM_HOME)/uvm_pkg.sv $(CFG_SRC) $(STD_UVM_SRC) $(PKG_SRC) \
	  tests/test_std_rv.sv $(abspath tests/uvm_dpi_verilator.cc)

test: $(SIM_BIN)
	@mkdir -p $(BUILD)/logs
	$(SIM_BIN) +UVM_NO_RELNOTES +UVM_TESTNAME=std_rv_test > $(BUILD)/logs/uvm_run.log 2>&1
	grep -E "STD_RV|UVM TEST PASSED|UVM_(ERROR|FATAL) [^:]" $(BUILD)/logs/uvm_run.log
	grep -q "UVM TEST PASSED" $(BUILD)/logs/uvm_run.log

docs:
	@mkdir -p $(BUILD)
	python3 $(DV_TESTKIT)/tools/dv_docs.py --src $(ALL_SV) \
	  --contract $(ALL_SV) --out $(BUILD)/docs.md

lint:
	$(UVMCHECK) --library '$(UVM_HOME)/**' \
	  --library '$(abspath $(STD_UVM_CONFIG))/**' \
	  --library '$(abspath $(STD_UVM))/**' \
	  -I $(UVM_HOME) -I $(STD_UVM_CONFIG)/sv -I $(STD_UVM)/sv -I sv \
	  $(UVM_HOME)/uvm_pkg.sv $(CFG_SRC) $(STD_UVM_SRC) $(PKG_SRC)

clean:
	rm -rf $(BUILD)

.PHONY: all build test docs lint clean
