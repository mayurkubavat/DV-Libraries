# DV-Libraries: Unified Obsidian Vault, Pattern Catalog, and Reusable SV/UVM Library Runner

PYTHON ?= python3

.PHONY: all check vault graph patterns-check docs lint test clean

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

lint:
	$(MAKE) -C libraries lint

test:
	$(MAKE) -C libraries test

clean:
	$(MAKE) -C libraries clean
	rm -rf patterns/build
