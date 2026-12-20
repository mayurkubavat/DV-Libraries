# DV-Libraries: Unified Obsidian Vault, Pattern Catalog, and Reusable SV/UVM Library Runner

PYTHON ?= python3

.PHONY: all check vault graph patterns-check docs lint lint-sv lint-repo test test-dual-sim clean

all: vault patterns-check docs lint test

check: vault patterns-check docs lint test-dual-sim

graph:
	$(PYTHON) tools/build_graph_index.py

vault: graph
	$(PYTHON) tools/check_vault.py

patterns-check:
	$(MAKE) -C patterns check

docs:
	$(MAKE) -C libraries docs
	@echo "=== [docs] patterns/examples (all .sv) ==="
	$(PYTHON) libraries/dv_testkit/tools/dv_docs.py \
	  --src $(wildcard patterns/examples/*/*.sv)

lint-sv:
	$(MAKE) -C libraries lint

lint-repo:
	$(PYTHON) tools/lint_repo.py

lint: lint-sv lint-repo

test-dual-sim:
	$(PYTHON) -B -m unittest discover -s tools -p 'test_dual_sim_run.py'

test: test-dual-sim
	$(MAKE) -C libraries test

clean:
	$(MAKE) -C libraries clean
	rm -rf patterns/build libraries/dv_testkit/build
