# std_credit Makefile (Verilator 5.052 + UVM 2020.3.1 + dv_docs.py + uvmcheck)

UVM_HOME   ?= $(HOME)/Tools/uvm-core/src
DV_TESTKIT ?= ../dv_testkit
UVMCHECK   ?= $(HOME)/Tools/bin/uvmcheck

VFLAGS     := --binary -j 4 -O3 -Wno-fatal --timing -Isv \
              -CFLAGS -std=c++20 -MAKEFLAGS CFG_CXXFLAGS_PCH_I=-include

ifeq ($(shell uname -s),Darwin)
VFLAGS     += -MAKEFLAGS CFG_GCH_IF_CLANG=
UVM_SHIM    = -CFLAGS -I$(abspath $(DV_TESTKIT)/mk/macos)
endif

SV_ALL     := $(sort $(wildcard sv/*.sv sv/*.svh))
RTL_CASES  := clean warm_reset dynamic_init
MUT_CASES  := mut_underflow mut_overflow mut_early_return mut_starvation mut_leak_at_eot

all: docs lint test uvm

test: sv/std_credit_if.sv tests/test_std_credit_if.sv
	@mkdir -p build
	verilator $(VFLAGS) --timescale 1ns/1ps --Mdir build/obj_rtl \
	  --top-module test_std_credit_if sv/std_credit_if.sv tests/test_std_credit_if.sv
	@cd build && fail=0; \
	for c in $(RTL_CASES); do \
	  ./obj_rtl/Vtest_std_credit_if +CASE=$$c > rtl_$$c.log 2>&1; \
	  if grep -q "^TEST $$c PASSED" rtl_$$c.log && ! grep -q "%Error" rtl_$$c.log; then \
	    grep "^TEST $$c PASSED" rtl_$$c.log; \
	  else \
	    echo "TEST $$c FAILED"; cat rtl_$$c.log; fail=1; \
	  fi; \
	done; \
	for m in $(MUT_CASES); do \
	  case $$m in \
	    mut_underflow)    exp="Credit underflow" ;; \
	    mut_overflow)     exp="Credit overflow" ;; \
	    mut_early_return) exp="Premature credit return" ;; \
	    mut_starvation)   exp="Credit starvation" ;; \
	    mut_leak_at_eot)  exp="EOT credit leak" ;; \
	  esac; \
	  ./obj_rtl/Vtest_std_credit_if +verilator+error+limit+50 +CASE=$$m > rtl_$$m.log 2>&1 || true; \
	  if grep -q "^MUTANT $$m CAUGHT (error_count=1)" rtl_$$m.log && grep -q "$$exp" rtl_$$m.log; then \
	    grep "^MUTANT $$m CAUGHT" rtl_$$m.log; \
	  else \
	    echo "MUTANT $$m FAILED TO CATCH (expected '$$exp')"; cat rtl_$$m.log; fail=1; \
	  fi; \
	done; \
	exit $$fail

uvm: $(SV_ALL) tests/uvm/test_std_credit_uvm.sv tests/uvm/uvm_dpi_verilator.cc
	@mkdir -p build
	verilator $(VFLAGS) --timescale 1ns/1ps --vpi \
	  +define+UVM_HDL_NO_DPI +define+STD_CREDIT_UVM \
	  +incdir+$(UVM_HOME) -CFLAGS -I$(UVM_HOME)/dpi $(UVM_SHIM) \
	  --Mdir build/obj_uvm --top-module tb_top \
	  $(UVM_HOME)/uvm_pkg.sv sv/std_credit_pkg.sv sv/std_credit_if.sv \
	  tests/uvm/test_std_credit_uvm.sv $(abspath tests/uvm/uvm_dpi_verilator.cc)
	cd build && ./obj_uvm/Vtb_top +UVM_NO_RELNOTES > uvm_run.log 2>&1
	grep -E "STD_CREDIT|UVM TEST PASSED|UVM_(ERROR|FATAL) [^:]" build/uvm_run.log
	grep -q "UVM TEST PASSED" build/uvm_run.log

docs:
	@mkdir -p build
	python3 $(DV_TESTKIT)/tools/dv_docs.py --src $(SV_ALL) --contract $(SV_ALL) --out build/docs.md

lint:
	$(UVMCHECK) --library '$(UVM_HOME)/**' -I $(UVM_HOME) -I sv \
	  $(UVM_HOME)/uvm_pkg.sv sv/std_credit_pkg.sv sv/std_credit_if.sv

clean:
	rm -rf build

.PHONY: all test uvm docs lint clean
