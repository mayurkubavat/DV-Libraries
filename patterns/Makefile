PY := $(if $(wildcard .venv/bin/python),.venv/bin/python,python3)
PYTEST := $(if $(wildcard .venv/bin/pytest),.venv/bin/pytest,pytest)
export PATH := $(HOME)/Tools/bin:$(HOME)/bin:/opt/homebrew/bin:$(PATH)

.PHONY: venv test check-examples check-entries check-cites indexes assemble wordcount check

venv:
	python3 -m venv .venv && .venv/bin/pip install -q -r requirements.txt

test:
	$(PYTEST) -q

check-examples:
	sh scripts/check_examples.sh

check-entries:
	$(PY) scripts/check_entries.py catalog

check-cites:
	$(PY) scripts/check_cites.py paper/refs.bib paper catalog

indexes:
	$(PY) scripts/render_indexes.py catalog paper

assemble:
	$(PY) scripts/assemble_chapter.py catalog paper build/chapters

wordcount:
	$(PY) scripts/wordcount.py paper catalog

check: test check-examples check-entries check-cites
