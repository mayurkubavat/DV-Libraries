# STATUS: DV-Libraries

> Read first in every session. Update before ending a session that changes this repo.

## Current Milestone
Consolidated `dv-lib` (13 verified `std_*` SV-2012/UVM/C11 libraries + `dv_testkit`) and `dv-patterns` (32 pattern/smell catalog entries, 16 paired SV before/after examples, 6 literature streams, chapters 05–08, BibTeX, and Track C `cfg-*` carve-out scope) into the unified private Obsidian + AI-ready repository `DV-Libraries`.

## Next Actions
1. Expand `sources/venues/` with deep atomic notes for individual DVCon, Sunburst, Verilab, and Siemens Verification Horizons papers.
2. Add runnable 3rd-party VIP Anti-Corruption Wrapper reference + canary upgrade suite under `libraries/` and link from `playbooks/pb-wrap-third-party-vip.md`.
3. Add reproducible simulation performance microbenchmarks (`uvm_field_*` macros vs manual `do_*`, `uvm_config_db` globbing, objection throttling, DPI batching).
4. Evaluate Wave-4 `std_*` candidates (`std_clk_rst` per `sources/proposals/prop-std-clk-rst.md`, `std_lp`, `std_uvm_sb`, `std_csr`, `std_pipe`).
5. Continue Track C `cfg-*` paper drafting in `patterns/paper/2026-10-16-cfg-carveout-scope.md`.

## Decisions Log
- **2026-12-19:** Unified `dv-lib` and `dv-patterns` into private GitHub repository `mayurkubavat/DV-Libraries` with Obsidian MOCs (`moc/`), structured `sources/`, preserved `patterns/` and `libraries/` sub-trees (zero relative-path breakage), AI playbooks (`playbooks/`), and compiled `graph.json` (`tools/build_graph_index.py`, `tools/check_vault.py`).
- **2026-12-19:** Enforced house rules (no `clocking` blocks, no `modport` declarations) as an automated gate in `tools/check_vault.py`.
- **2026-11-12:** Completed `dv-lib` Wave 3 (`std_fifo`, `std_mem`, `std_cdc`, `std_ecc`, `std_irq`), bringing reusable packages to 13 `std_*` libraries (`946` documented public APIs).
- **2026-10-16:** Froze Track C `cfg-*` carve-out scope (all eight `cfg-*` entries in `patterns/paper/2026-10-16-cfg-carveout-scope.md`).
- **2026-09-10:** Compiled six literature streams into `sources/literature/`.

## Session Log
- **2026-12-19 (Patterns Lint & Uniform UVM NaturalDocs):** Eliminated mixed comment styles across all 36 `patterns/examples/` SV/SVH files (`after.sv`, `before.sv`, `_smoke`, `uvm_stub`), `libraries/std_perf/sv/std_perf_probes.sv`, and `libraries/dv_testkit/tests/toy/toy_top.sv`. Rewrote all 16 `patterns/examples/*/after.sv` to eliminate `SVL-STY-104`, `SVL-STY-009`, `SVL-STY-015`, `SVL-STY-103`, `SVL-MNT-038`, `UVM-PHS-001`, `UVM-SEQ-020`, `SVL-NAM-005/112`, `UVM-CMP-025`, `SVL-PRF-006`, and `SVL-COR-027` warnings; expanded `make docs`, `check_vault.py`, and `lint_repo.py` to cover all 36 `patterns/` SV/SVH files (`0` errors, `0` doc problems). Ran live `tools/dual_sim_run.py` (`svpp` + `verilator`) on `dv_testkit/tests/toy/toy_top.sv`: fixed real IEEE 1800-2023 §6.21 initializer bug caught by `svpp` and flagged an `svpp` runtime string-indexing/cast divergence in `dv_vec_pkg::parse`.
- **2026-12-19 (Naming, Lint, NaturalDocs & Dual-Sim):** Standardized all vault markdown filenames (`moc-*`, `venue-*`, `lit-*`, `prop-*`, `pb-*`, `tpl-*`), deployed `.svlang-lint/config.py` (`preset = "all"` + full style & naming rules) across all libraries & pattern `after.sv` examples, resolved all SV lint errors (`SVL-OOP-007`, `SVL-COR-016`, `SVL-COR-008`, `SVL-TYP-001`, `UVM-TLM-010/011`, `SVL-PRT-003`), implemented UVM-style NaturalDocs across all 144 non-smell SV/SVH files (1,459 public APIs, 0 problems), added `tools/lint_repo.py` covering Shell (`shellcheck`), C/C++ (`clang`/`clang++`), Python (AST/style), JSON, YAML/Markdown, and SV examples, and added dual-simulator (`svpp` + `verilator` parallel) policy + `tools/dual_sim_run.py` + `playbooks/pb-dual-simulator-verification.md`.
- **2026-12-19:** Consolidated `dv-lib` and `dv-patterns` into `DV-Libraries`, created Obsidian vault structure (`moc/`, `sources/venues/`, `playbooks/`, `templates/`, `tools/`), verified full test/doc/lint/vault gates, published private `mayurkubavat/DV-Libraries`, and retired old local `dv-lib` and `dv-patterns`.
