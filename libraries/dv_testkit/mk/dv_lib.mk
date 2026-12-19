# dv_lib.mk - the spec / model / SV unit-test flow shared by every dv_* library.
#
# A library Makefile sets these and includes this file:
#   LIB_NAME     dv_perf
#   SPEC_SRC     files whose CONTRACT text is the spec (sv/*.svh)
#   MODEL_SRC    model sources (model/*.h model/*.cpp); MODEL_MAIN = the vector runner
#   UNIT_TESTS   unit test sources that cite clauses ("[id]" in check messages)
#   VEC_SIM      command that runs one vector on the SV implementation:
#                $(call VEC_SIM,<vec>,<results>) must print "VEC ... PASSED"
#   VEC_SIM_DEP  what VEC_SIM needs built first
#   GEN_VEC      command that writes a random vector: $(call GEN_VEC,<seed>,<file>)
#   DOC_SRC      files whose public API must carry docstrings (default: sv/ c/
#                model/ tools/ sources); DOC_CONTRACT files that must have a
#                CONTRACT section (default: SPEC_SRC)
#
# Targets added:
#   make model    build the SystemC reference model (needs SystemC)
#   make spec     clause traceability -> build/trace.md (fails on unchecked clauses)
#   make vec      every spec/vectors/*.vec on the model AND the SV library, then compared
#   make xcheck   random vectors (XSEEDS) on both, compared under spec/tolerance.rules
#   make tri      spec + vec + xcheck
#   make docs     every public API has a docstring -> build/docs.md (tools/dv_docs.py)
#
# SystemC: SYSTEMC_HOME=<install> (include/ and lib/, lib-linux64/ or
# lib-macosx64/, lib-macosarm64/), else pkg-config systemc.
DV_TESTKIT ?= ../dv_testkit
BUILD      ?= build
XSEEDS     ?= 1 2 3 4 5
ifdef SYSTEMC_HOME
  SC_LIBDIR := $(firstword $(wildcard $(SYSTEMC_HOME)/lib-linux64 $(SYSTEMC_HOME)/lib-macosx64 $(SYSTEMC_HOME)/lib-macosarm64 $(SYSTEMC_HOME)/lib))
  SC_FLAGS  := -I$(SYSTEMC_HOME)/include -L$(SC_LIBDIR) -Wl,-rpath,$(SC_LIBDIR) -lsystemc
else
  SC_FLAGS  := $(shell pkg-config --cflags --libs systemc 2>/dev/null)
endif
MODEL_BIN  := $(BUILD)/$(LIB_NAME)_model
VECTORS    ?= $(sort $(wildcard spec/vectors/*.vec))
DOC_SRC    ?= $(sort $(wildcard sv/*.sv sv/*.svh c/*.c c/*.h model/*.h model/*.cpp tools/*.py))
DOC_CONTRACT ?= $(SPEC_SRC)

$(MODEL_BIN): $(MODEL_SRC) $(DV_TESTKIT)/model/dv_vec.h
	@mkdir -p $(BUILD)
	@if [ -z "$(SC_FLAGS)" ]; then echo "SystemC not found: set SYSTEMC_HOME (see dv_testkit/README.md)"; exit 1; fi
	$(CXX) -std=c++17 -O2 -Wall -Wextra -I$(DV_TESTKIT)/model -o $@ $(MODEL_MAIN) $(SC_FLAGS)
model: $(MODEL_BIN)

spec:
	@mkdir -p $(BUILD)
	python3 $(DV_TESTKIT)/tools/dv_spec.py --spec $(SPEC_SRC) --model $(MODEL_SRC) --vectors $(VECTORS) \
	  --tests $(UNIT_TESTS) $(if $(wildcard spec/waivers.txt),--waivers spec/waivers.txt) --out $(BUILD)/trace.md

# One vector: model run, SV run, compare. $(1) = vector, $(2) = results stem.
define run_vec
	SYSTEMC_DISABLE_COPYRIGHT_MESSAGE=1 $(MODEL_BIN) $(1) $(2).model.txt | grep -E "^(VEC|FAIL)" | sed 's/^/model: /'; \
	$(call VEC_SIM,$(1),$(2).sv.txt) | grep -E "^(VEC|FAIL)" | sed 's/^/sv:    /'; \
	python3 $(DV_TESTKIT)/tools/dv_xcheck.py $(2).sv.txt $(2).model.txt --rules spec/tolerance.rules --name $(notdir $(2))
endef

vec: $(MODEL_BIN) $(VEC_SIM_DEP)
	@mkdir -p $(BUILD)/vec
	@for v in $(VECTORS); do $(call run_vec,$$v,$(BUILD)/vec/$$(basename $$v .vec)); done | tee $(BUILD)/vec.log
	@! grep -qE "FAILED|MISMATCH" $(BUILD)/vec.log

xcheck: $(MODEL_BIN) $(VEC_SIM_DEP)
	@mkdir -p $(BUILD)/xcheck
	@for s in $(XSEEDS); do $(call GEN_VEC,$$s,$(BUILD)/xcheck/rand_$$s.vec); \
	  $(call run_vec,$(BUILD)/xcheck/rand_$$s.vec,$(BUILD)/xcheck/rand_$$s); done | tee $(BUILD)/xcheck.log
	@! grep -qE "FAILED|MISMATCH" $(BUILD)/xcheck.log

docs:
	@mkdir -p $(BUILD)
	python3 $(DV_TESTKIT)/tools/dv_docs.py --src $(DOC_SRC) --contract $(DOC_CONTRACT) --out $(BUILD)/docs.md

tri: spec vec xcheck
.PHONY: model spec vec xcheck tri docs
