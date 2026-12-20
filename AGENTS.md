# AGENTS.md — DV-Libraries

`DV-Libraries` is a public Obsidian-navigable, AI-operable, unit-provable Design Verification knowledge base and reusable verification library repository consolidating industry research (DVCon, SNUG, Sunburst/Paradigm Works, Verilab, Siemens/Verification Horizons, Doulos, AMIQ, Accellera), pattern/smell catalogs, runnable SV-2012/UVM/C11 libraries, verification proofs, and classic UVM examples/projects.

- Read `STATUS.md` first; update it before ending any session that changes this repo.
- Start AI architecture lookups from `graph.json` and `moc/moc-home.md`.

## Repository Map

| Layer | Directory | Contents |
| :--- | :--- | :--- |
| **Maps of Content** | `moc/` | Obsidian entry points (`moc-home.md`, OOP, Config, UVC/VIP, Sim Perf, SWE/Testing, Literature) |
| **Sources** | `sources/` | `literature/` (6 frozen research streams + gaps), `venues/` (Sunburst, Verilab, Siemens/VH, SV-OOP/SVUnit), `proposals/` |
| **Patterns** | `patterns/` | Atomic pattern & smell catalog (`catalog/*.md`), before/after SV fragments (`examples/`), BibTeX & generated appendices (`paper/`), validators (`scripts/`, `tests/`) |
| **Libraries** | `libraries/` | Production `std_uvm_*` and `std_<domain>` SV-2012/UVM 2020.3.1/C11 packages + `dv_testkit/` (`dv_docs.py`, `dv_spec.py`) |
| **Playbooks** | `playbooks/` | AI-executable decision trees (3rd-party VIP wrapping, on-the-fly reset, sim perf triage, 4-tier UVC proofs) |
| **Examples & Projects** | `examples/`, `projects/` | Classic standalone UVM feature examples (`uvm_barrier`, `uvm_heartbeat`, `uvm_report_catcher`) and protocol UVM testbenches (preserved from `UVM-Examples`) |
| **Templates & Tools** | `templates/`, `tools/` | Obsidian note templates, `build_graph_index.py`, `check_vault.py`, `lint_repo.py`, `dual_sim_run.py` |

## Mandatory Coding & Knowledge Standards

1. **No `clocking` blocks or `modport` declarations** anywhere in RTL, interfaces, UVM testbenches, or pattern `after.sv` examples. Drive and sample plain `interface` signals directly on `@(posedge vif.clk)` with non-blocking assignments (`<=`), and use explicit module port lists or typed structs.
   - Legacy papers digested in `sources/` may mention them historically; every pattern card and implementation must translate them cleanly to plain signals.
2. **Preserve tool-verified schemas:**
   - Entries in `patterns/catalog/` follow `patterns/scripts/entries.py` frontmatter and must pass `make patterns-check`.
   - Packages in `libraries/std_*` follow NaturalDocs + `CONTRACT` docstring conventions and must pass `make docs`, `make lint`, and `make test`.
3. **Keep the AI graph current:** After adding or editing notes, patterns, libraries, or playbooks, run `make vault` to rebuild `graph.json` and verify wikilinks + house rules.
4. **Dual-Simulator Verification (`svpp` + `verilator` in parallel):**
   - Whenever running SystemVerilog/UVM simulations or validating new/modified libraries, run **both `svpp` (SV++) and `verilator` in parallel** (e.g., via `tools/dual_sim_run.py` or parallel shell invocations) on the same testbench and stimulus.
   - **Read and analyze both outputs:** compare exit codes, compile diagnostics, `UVM TEST PASSED` / `UVM_ERROR` / `UVM_FATAL` counts, and functional check outputs.
   - **Match:** If both pass with matching functional output, report `DUAL-SIM MATCH (PASS)`.
   - **Failure or Divergence:** Flag the exact discrepancy immediately and triage the root cause against IEEE 1800-2023 semantics before changing code — explicitly classify whether the issue is:
     - **SV++ (`svpp`) simulator issue** (e.g., parser/elaborator gap, UVM/DPI/event-kernel divergence; verify with `svpp diagnose` / `svpp diff-traces` and record a reproducer),
     - **Verilator issue** (e.g., `--timing` scheduling quirk, 4-state/X-prop limitation, UVM DPI shim quirk), or
     - **Real SV/UVM library or testbench bug** (exposed by stricter semantics in one simulator).
   - See `playbooks/pb-dual-simulator-verification.md` for the full triage decision matrix.

## Verification Commands

```bash
make vault           # Rebuild graph.json, verify wikilinks, zero clocking/modport, NaturalDocs headers
make patterns-check  # pytest + Verible example parse + catalog schema + BibTeX citation audit
make docs            # Verify UVM-style NaturalDocs + CONTRACT clauses across libraries & pattern after.sv
make lint            # Run svlang lint (.svlang-lint/config.py, preset=all) + tools/lint_repo.py (sh/c/c++/py/json/md)
make test            # Compile and run all Verilator + UVM 2020.3.1 + pytest library suites
make check           # Run vault + patterns-check + docs + lint
```

Done = all relevant checks pass and their commands/outputs are reported.
