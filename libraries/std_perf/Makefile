# std_perf build (self-contained C11 DPI core + SV/UVM + dashboard tools).
#
#   make lib       -> build/libstd_perf.so
#   make test      -> Verilator self-test (+ warm-reset, >5k tags, JSON & trace checks)
#   make suite     -> Contract test suite (tests/suite)
#   make pytest    -> Python unittest suite (diff, html dashboard, sqlite trend)
#   make uvm       -> UVM glue test (UVM_HOME=$(HOME)/Tools/uvm-core/src)
#   make docs      -> dv_docs.py docstring & CONTRACT gate
#   make lint      -> uvmcheck lint gate
#   make all-tests -> test + suite + pytest

DV_TESTKIT ?= ../dv_testkit
UVM_HOME   ?= $(HOME)/Tools/uvm-core/src
UVMCHECK   ?= $(HOME)/Tools/bin/uvmcheck
CC         ?= gcc
SVDPI_INC  ?= $(shell verilator --getenv VERILATOR_ROOT)/include/vltstd
CFLAGS     += -O2 -fPIC -fvisibility=hidden -Wall -Wextra -Werror -std=c11 -D_GNU_SOURCE -Ic -I$(SVDPI_INC)
SRCS       := c/std_perf.c c/dv_dpi_common.c
LIB        := build/libstd_perf.so
VFLAGS     := --binary -j 4 -O3 -Wno-fatal --timing -Isv -CFLAGS -std=c++20 -MAKEFLAGS CFG_CXXFLAGS_PCH_I=-include

ifeq ($(shell uname -s),Darwin)
SOFLAGS   = -undefined dynamic_lookup -Wl,-install_name,@rpath/$(notdir $@)
VFLAGS   += -MAKEFLAGS CFG_GCH_IF_CLANG=
UVM_SHIM  = -CFLAGS -I$(abspath $(DV_TESTKIT)/mk/macos)
endif

SV        := sv/std_perf_pkg.sv sv/std_perf_probes.sv
SPEC_SRC  := $(wildcard sv/*.svh) sv/std_perf_uvm_pkg.sv
DOC_CONTRACT := $(filter-out sv/std_perf_dpi.svh,$(SPEC_SRC))

lib: $(LIB)
$(LIB): $(SRCS) c/dv_dpi.h
	@mkdir -p build
	$(CC) $(CFLAGS) -shared $(SOFLAGS) -o $@ $(SRCS) -lm

test: $(LIB)
	verilator $(VFLAGS) --Mdir build/obj_test --top-module test_std_perf $(SV) tests/toy_duts.sv tests/test_std_perf.sv \
	  -LDFLAGS "-L$(abspath build) -Wl,-rpath,$(abspath build) -lstd_perf"
	cd build && ./obj_test/Vtest_std_perf
	python3 tools/std_perf_diff.py check build/std_perf.json build/std_perf_trace.json
	python3 tools/std_perf_html.py build/std_perf.json -o build/sample_dashboard.html --trace build/std_perf_trace.json --title "std_perf SoC Verification Dashboard"

SUITE_TESTS := metric_hist metric_span metric_rate metric_gauge metric_bins counter_ratio labels txn watch \
               bw util credit region qos expect probes msg finish knobs
SUITE_SEEDS := 1 7 42 1234 99999
SUITE_RAND  := random lspan

suite: $(LIB)
	verilator $(VFLAGS) --Mdir build/obj_suite --top-module suite_top -Itests/suite $(SV) tests/suite/suite_top.sv \
	  -LDFLAGS "-L$(abspath build) -Wl,-rpath,$(abspath build) -lstd_perf"
	@cd build && fail=0; \
	for t in $(SUITE_TESTS); do ./obj_suite/Vsuite_top +TEST=$$t > suite_$$t.log 2>&1; \
	  if grep -q "^TEST $$t PASSED" suite_$$t.log; then grep "^TEST" suite_$$t.log; \
	  else echo "TEST $$t FAILED"; cat suite_$$t.log; fail=1; fi; done; \
	for r in $(SUITE_RAND); do for s in $(SUITE_SEEDS); do \
	  ./obj_suite/Vsuite_top +TEST=$$r +verilator+seed+$$s > suite_$${r}_$$s.log 2>&1; \
	  if grep -q "^TEST $$r PASSED" suite_$${r}_$$s.log; then echo "$$(grep ^TEST suite_$${r}_$$s.log) seed $$s"; \
	  else echo "TEST $$r seed $$s FAILED"; cat suite_$${r}_$$s.log; fail=1; fi; done; done; \
	exit $$fail

uvm: $(LIB)
	verilator $(VFLAGS) --timescale 1ns/1ps --vpi +define+UVM_HDL_NO_DPI +define+STD_PERF_UVM +incdir+$(UVM_HOME) \
	  -CFLAGS -I$(UVM_HOME)/dpi $(UVM_SHIM) --Mdir build/obj_uvm --top-module tb_top $(UVM_HOME)/uvm_pkg.sv $(SV) \
	  sv/std_perf_uvm_pkg.sv tests/uvm/test_std_perf_uvm.sv $(abspath tests/uvm/uvm_dpi_verilator.cc) \
	  -LDFLAGS "-L$(abspath build) -Wl,-rpath,$(abspath build) -lstd_perf"
	cd build && ./obj_uvm/Vtb_top +UVM_NO_RELNOTES | tee uvm_run.log | grep -E "UVM_(ERROR|FATAL) [^:]|UVM TEST|STD_PERF_CHECK"
	grep -q "UVM TEST PASSED" build/uvm_run.log

pytest:
	@mkdir -p build
	python3 -m unittest discover -s tests/py -v

docs:
	@mkdir -p build
	python3 $(DV_TESTKIT)/tools/dv_docs.py --src $(SPEC_SRC) sv/std_perf_probes.sv c/std_perf.c $(wildcard tools/*.py) \
	  --contract $(DOC_CONTRACT) c/std_perf.c --out build/docs.md

lint:
	$(UVMCHECK) --library '$(UVM_HOME)/**' -I $(UVM_HOME) -I sv \
	  $(UVM_HOME)/uvm_pkg.sv sv/std_perf_pkg.sv sv/std_perf_probes.sv sv/std_perf_uvm_pkg.sv

all-tests: test suite pytest

clean:
	rm -rf build

.PHONY: lib test suite uvm pytest docs lint all-tests clean
