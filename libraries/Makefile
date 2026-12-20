# dvlib: Top-level build, documentation, lint, and simulation runner.

STD_LIBS := std_uvm_config std_uvm std_uvm_probe \
            std_rv std_credit std_arb std_tag \
            std_fifo std_mem std_cdc std_ecc std_irq

SVLANG_CONFIG := $(abspath ../.svlang-lint/config.py)
UVMCHECK      ?= svlang lint --config $(SVLANG_CONFIG) --no-frames
export UVMCHECK

all: docs lint test

docs:
	@for dir in $(STD_LIBS) std_perf; do \
	  echo "=== [docs] $$dir ==="; \
	  $(MAKE) -C $$dir docs || exit 1; \
	done
	@echo "=== [docs] dv_testkit ==="
	@mkdir -p dv_testkit/build
	python3 dv_testkit/tools/dv_docs.py --src dv_testkit/sv/dv_vec_pkg.sv --contract dv_testkit/sv/dv_vec_pkg.sv --out dv_testkit/build/docs.md

lint:
	@for dir in $(STD_LIBS) std_perf; do \
	  echo "=== [lint] $$dir ==="; \
	  $(MAKE) -C $$dir lint || exit 1; \
	done
	@echo "=== [lint] dv_testkit ==="
	$(UVMCHECK) dv_testkit/sv/dv_vec_pkg.sv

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
