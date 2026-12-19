# STATUS: DV-Libraries

> Read first in every session. Update before ending a session that changes this repo.

## Current Milestone
Consolidated `dv-lib` (13 verified `std_*` SV-2012/UVM/C11 libraries + `dv_testkit`) and `dv-patterns` (32 pattern/smell catalog entries, 16 paired SV before/after examples, 6 literature streams, chapters 05–08, BibTeX, and Track C `cfg-*` carve-out scope) into the unified private Obsidian + AI-ready repository `DV-Libraries`.

## Next Actions
1. Expand `sources/venues/` with deep atomic notes for individual DVCon, Sunburst, Verilab, and Siemens Verification Horizons papers.
2. Add runnable 3rd-party VIP Anti-Corruption Wrapper reference + canary upgrade suite under `libraries/` and link from `playbooks/wrap-third-party-vip.md`.
3. Add reproducible simulation performance microbenchmarks (`uvm_field_*` macros vs manual `do_*`, `uvm_config_db` globbing, objection throttling, DPI batching).
4. Evaluate Wave-4 `std_*` candidates (`std_clk_rst` per `sources/proposals/std_clk_rst_proposal.md`, `std_lp`, `std_uvm_sb`, `std_csr`, `std_pipe`).
5. Continue Track C `cfg-*` paper drafting in `patterns/paper/2026-10-16-cfg-carveout-scope.md`.

## Decisions Log
- **2026-12-19:** Unified `dv-lib` and `dv-patterns` into private GitHub repository `mayurkubavat/DV-Libraries` with Obsidian MOCs (`MOC/`), structured `sources/`, preserved `patterns/` and `libraries/` sub-trees (zero relative-path breakage), AI playbooks (`playbooks/`), and compiled `graph.json` (`tools/build_graph_index.py`, `tools/check_vault.py`).
- **2026-12-19:** Enforced house rules (no `clocking` blocks, no `modport` declarations) as an automated gate in `tools/check_vault.py`.
- **2026-11-12:** Completed `dv-lib` Wave 3 (`std_fifo`, `std_mem`, `std_cdc`, `std_ecc`, `std_irq`), bringing reusable packages to 13 `std_*` libraries (`946` documented public APIs).
- **2026-10-16:** Froze Track C `cfg-*` carve-out scope (all eight `cfg-*` entries in `patterns/paper/2026-10-16-cfg-carveout-scope.md`).
- **2026-09-10:** Compiled six literature streams into `sources/literature/`.

## Session Log
- **2026-12-19:** Consolidated `dv-lib` and `dv-patterns` into `DV-Libraries`, created Obsidian vault structure (`MOC/`, `sources/venues/`, `playbooks/`, `templates/`, `tools/`), verified full test/doc/lint/vault gates, published private `mayurkubavat/DV-Libraries`, and retired old local `dv-lib` and `dv-patterns`.
