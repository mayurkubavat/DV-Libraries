# dvlib: Top-level build, documentation, lint, and simulation runner.

STD_LIBS := std_uvm_config std_uvm std_uvm_probe \
            std_rv std_credit std_arb std_tag \
            std_fifo std_mem std_cdc std_ecc std_irq

UVMCHECK ?= $(if $(wildcard $(HOME)/Tools/bin/uvmcheck-slang),$(HOME)/Tools/bin/uvmcheck-slang,$(if $(shell command -v svlang 2>/dev/null),svlang lint,$(HOME)/Tools/bin/uvmcheck))
export UVMCHECK

all: docs lint test

docs:
	@for dir in $(STD_LIBS) std_perf; do \
	  echo "=== [docs] $$dir ==="; \
	  $(MAKE) -C $$dir docs || exit 1; \
	done

lint:
	@for dir in $(STD_LIBS) std_perf; do \
	  echo "=== [lint] $$dir ==="; \
	  $(MAKE) -C $$dir lint || exit 1; \
	done

test:
	@for dir in $(STD_LIBS); do \
	  echo "=== [test] $$dir ==="; \
	  $(MAKE) -C $$dir test || exit 1; \
	done
	$(MAKE) -C std_credit uvm
	$(MAKE) -C std_perf lib test uvm pytest
	$(MAKE) -C dv_testkit unit

clean:
	@for dir in $(STD_LIBS) std_perf; do \
	  $(MAKE) -C $$dir clean; \
	done

.PHONY: all docs lint test clean
