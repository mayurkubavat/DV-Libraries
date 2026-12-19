# dv_testkit self-test: the shared runners and tools obey their own CONTRACT.
#
#   make test   -> tool unit tests (tests/test_tools.py) + runner vectors on
#                  both runners (C++ toy library, SV toy library on Verilator)
#   make spec   -> clause traceability for the testkit's own clauses
#   make docs   -> every public API of the testkit has a docstring
#   make unit   -> docs + spec + test
#
# Needs python3, a C++17 compiler and Verilator; no SystemC.
BUILD   ?= build
CXX     ?= g++
VFLAGS  := --binary -j 4 -Wno-fatal -Wno-lint -Wno-style --timing -CFLAGS -std=c++20 -MAKEFLAGS CFG_CXXFLAGS_PCH_I=-include
ifeq ($(shell uname -s),Darwin)
VFLAGS  += -MAKEFLAGS CFG_GCH_IF_CLANG=
endif
VECTORS := tests/vec/pass.vec tests/vec/fail.vec
FAIL_LINE := FAILED (12 of 11 checks)

$(BUILD)/toy: tests/toy/toy_main.cpp tests/toy/toy_lib.h model/dv_vec.h
	@mkdir -p $(BUILD)
	$(CXX) -std=c++17 -O1 -Wall -Wextra -Imodel -o $@ tests/toy/toy_main.cpp

$(BUILD)/obj_toy/Vtoy_top: sv/dv_vec_pkg.sv tests/toy/toy_top.sv
	verilator $(VFLAGS) --timescale 1ns/1ns --Mdir $(BUILD)/obj_toy --top-module toy_top sv/dv_vec_pkg.sv tests/toy/toy_top.sv

pytest:
	python3 -m unittest discover -s tests -p 'test_*.py'

# pass.vec must pass on both runners with identical results; fail.vec must
# fail every check, with the same count and results on both.
vec: $(BUILD)/toy $(BUILD)/obj_toy/Vtoy_top
	@mkdir -p $(BUILD)/vec
	$(BUILD)/toy tests/vec/pass.vec $(BUILD)/vec/pass.cpp.txt
	$(BUILD)/obj_toy/Vtoy_top +VEC=tests/vec/pass.vec +OUT=$(BUILD)/vec/pass.sv.txt | tee $(BUILD)/vec/pass.sv.log | grep -E "^(VEC|FAIL)"
	@! grep -q FAIL $(BUILD)/vec/pass.sv.log
	python3 tools/dv_xcheck.py $(BUILD)/vec/pass.sv.txt $(BUILD)/vec/pass.cpp.txt --name pass
	! $(BUILD)/toy tests/vec/fail.vec $(BUILD)/vec/fail.cpp.txt > $(BUILD)/vec/fail.cpp.log
	$(BUILD)/obj_toy/Vtoy_top +VEC=tests/vec/fail.vec +OUT=$(BUILD)/vec/fail.sv.txt > $(BUILD)/vec/fail.sv.log
	@grep -q "$(FAIL_LINE)" $(BUILD)/vec/fail.cpp.log || { echo "C++ runner: want '$(FAIL_LINE)'"; cat $(BUILD)/vec/fail.cpp.log; exit 1; }
	@grep -q "$(FAIL_LINE)" $(BUILD)/vec/fail.sv.log || { echo "SV runner: want '$(FAIL_LINE)'"; cat $(BUILD)/vec/fail.sv.log; exit 1; }
	@diff <(grep ^FAIL $(BUILD)/vec/fail.cpp.log) <(grep ^FAIL $(BUILD)/vec/fail.sv.log) || { echo "runners print different FAIL lines"; exit 1; }
	python3 tools/dv_xcheck.py $(BUILD)/vec/fail.sv.txt $(BUILD)/vec/fail.cpp.txt --name fail
	@echo "VEC self-test PASSED (pass.vec passes, fail.vec fails all 11 checks, on both runners)"

test: pytest vec

spec:
	@mkdir -p $(BUILD)
	python3 tools/dv_spec.py --spec model/dv_vec.h tools/dv_xcheck.py tools/dv_spec.py tools/dv_docs.py \
	  --model sv/dv_vec_pkg.sv --vectors $(VECTORS) --tests tests/test_tools.py --out $(BUILD)/trace.md

docs:
	@mkdir -p $(BUILD)
	python3 tools/dv_docs.py --src sv/dv_vec_pkg.sv model/dv_vec.h tools/*.py \
	  --contract model/dv_vec.h tools/dv_xcheck.py tools/dv_spec.py tools/dv_docs.py --out $(BUILD)/docs.md

unit: docs spec test

clean:
	rm -rf $(BUILD)
.PHONY: pytest vec test spec docs unit clean
SHELL := /bin/bash
