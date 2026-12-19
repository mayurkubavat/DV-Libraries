# AGENTS.md — DV-Libraries

`DV-Libraries` is a private Obsidian-navigable, AI-operable, unit-provable Design Verification knowledge base and reusable verification library repository consolidating industry research (DVCon, SNUG, Sunburst/Paradigm Works, Verilab, Siemens/Verification Horizons, Doulos, AMIQ, Accellera), pattern/smell catalogs, runnable SV-2012/UVM/C11 libraries, and verification proofs.

- Read `STATUS.md` first; update it before ending any session that changes this repo.
- Start AI architecture lookups from `graph.json` and `MOC/00-Home.md`.

## Repository Map

| Layer | Directory | Contents |
| :--- | :--- | :--- |
| **Maps of Content** | `MOC/` | Obsidian entry points (`00-Home.md`, OOP, Config, UVC/VIP, Sim Perf, SWE/Testing, Literature) |
| **Sources** | `sources/` | `literature/` (6 frozen research streams + gaps), `venues/` (Sunburst, Verilab, Siemens/VH, SV-OOP/SVUnit), `proposals/` |
| **Patterns** | `patterns/` | Atomic pattern & smell catalog (`catalog/*.md`), before/after SV fragments (`examples/`), manuscript & BibTeX (`paper/`), validators (`scripts/`, `tests/`) |
| **Libraries** | `libraries/` | Production `std_uvm_*` and `std_<domain>` SV-2012/UVM 2020.3.1/C11 packages + `dv_testkit/` (`dv_docs.py`, `dv_spec.py`) |
| **Playbooks** | `playbooks/` | AI-executable decision trees (3rd-party VIP wrapping, on-the-fly reset, sim perf triage, 4-tier UVC proofs) |
| **Templates & Tools** | `templates/`, `tools/` | Obsidian note templates, `build_graph_index.py`, `check_vault.py` |

## Mandatory Coding & Knowledge Standards

1. **No `clocking` blocks or `modport` declarations** anywhere in RTL, interfaces, UVM testbenches, or pattern `after.sv` examples. Drive and sample plain `interface` signals directly on `@(posedge vif.clk)` with non-blocking assignments (`<=`), and use explicit module port lists or typed structs.
   - Legacy papers digested in `sources/` may mention them historically; every pattern card and implementation must translate them cleanly to plain signals.
2. **Preserve tool-verified schemas:**
   - Entries in `patterns/catalog/` follow `patterns/scripts/entries.py` frontmatter and must pass `make patterns-check`.
   - Packages in `libraries/std_*` follow NaturalDocs + `CONTRACT` docstring conventions and must pass `make docs`, `make lint`, and `make test`.
3. **Keep the AI graph current:** After adding or editing notes, patterns, libraries, or playbooks, run `make vault` to rebuild `graph.json` and verify wikilinks + house rules.

## Verification Commands

```bash
make vault           # Rebuild graph.json, verify wikilinks, check zero clocking/modport
make patterns-check  # pytest + Verible example parse + catalog schema + BibTeX citation audit
make docs            # Verify NaturalDocs + CONTRACT clauses across all 13 std_* libraries
make lint            # Run svlang lint across all 13 std_* libraries
make test            # Compile and run all Verilator + UVM 2020.3.1 + pytest library suites
make check           # Run vault + patterns-check + docs + lint
```

Done = all relevant checks pass and their commands/outputs are reported.
