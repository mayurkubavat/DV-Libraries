# DV-Libraries: Unified Obsidian Vault, Pattern Catalog, and Reusable SV/UVM Library Runner

PYTHON ?= python3

.PHONY: all check vault graph patterns-check docs lint lint-sv lint-repo test clean

all: vault patterns-check docs lint test

check: vault patterns-check docs lint

graph:
	$(PYTHON) tools/build_graph_index.py

vault: graph
	$(PYTHON) tools/check_vault.py

patterns-check:
	$(MAKE) -C patterns check

docs:
	$(MAKE) -C libraries docs
	@echo "=== [docs] patterns/examples/*/after.sv ==="
	$(PYTHON) libraries/dv_testkit/tools/dv_docs.py \
	  --src $(filter-out patterns/examples/_smoke/after.sv,$(wildcard patterns/examples/*/after.sv))

lint-sv:
	$(MAKE) -C libraries lint

lint-repo:
	$(PYTHON) tools/lint_repo.py

lint: lint-sv lint-repo

test:
	$(MAKE) -C libraries test

clean:
	$(MAKE) -C libraries clean
	rm -rf patterns/build libraries/dv_testkit/build
