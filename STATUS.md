# STATUS: DV-Libraries

> Read first in every session. Update before ending a session that changes this repo.

## Current Milestone
Published `DV-Libraries` publicly (Apache-2.0) by merging the consolidated reusable verification library suite (13 `std_*` SV-2012/UVM/C11 packages + `dv_testkit`), 32-entry pattern/smell catalog (16 paired SV before/after examples, 6 literature streams, BibTeX & generated appendices), Obsidian MOCs, and AI playbooks onto the `UVM-Examples` repository (`examples/` and `projects/` preserved in-place with full git history, stars, forks, and GitHub redirects). Unpublished Track C manuscript drafts remain in the private `mayurkubavat/_DV-Libraries` repository.

## Next Actions
1. Expand `sources/venues/` with deep atomic notes for individual DVCon, Sunburst, Verilab, and Siemens Verification Horizons papers.
2. Add runnable 3rd-party VIP Anti-Corruption Wrapper reference + canary upgrade suite under `libraries/` and link from `playbooks/pb-wrap-third-party-vip.md`.
3. Add reproducible simulation performance microbenchmarks (`uvm_field_*` macros vs manual `do_*`, `uvm_config_db` globbing, objection throttling, DPI batching).
4. Evaluate Wave-4 `std_*` candidates (`std_clk_rst` per `sources/proposals/prop-std-clk-rst.md`, `std_lp`, `std_uvm_sb`, `std_csr`, `std_pipe`).
5. Modernize and add Verilator/SV++ CI smoke targets for classic `examples/` and `projects/` testbenches.

## Decisions Log
- **2026-12-19:** Published `DV-Libraries` publicly under Apache-2.0 by migrating onto `mayurkubavat/UVM-Examples` (renamed to `mayurkubavat/DV-Libraries`), preserving all stars, forks, redirects, `examples/`, `projects/`, and git history (`git merge --allow-unrelated-histories`, no force-push). Kept unpublished Track C manuscript drafts in private `mayurkubavat/_DV-Libraries` and excluded them from public history.
- **2026-12-19:** Unified `dv-lib` and `dv-patterns` with Obsidian MOCs (`moc/`), structured `sources/`, `patterns/`, `libraries/`, AI playbooks (`playbooks/`), and compiled `graph.json` (`tools/build_graph_index.py`, `tools/check_vault.py`).
- **2026-12-19:** Enforced house rules (no `clocking` blocks, no `modport` declarations) as an automated gate in `tools/check_vault.py`.
- **2026-11-12:** Completed `dv-lib` Wave 3 (`std_fifo`, `std_mem`, `std_cdc`, `std_ecc`, `std_irq`), bringing reusable packages to 13 `std_*` libraries (`946` documented public APIs).
- **2026-09-10:** Compiled six literature streams into `sources/literature/`.

## Session Log
- **2026-12-19 (Linux validation)** Matched the C and DPI lint flags to the build, including the GNU C library feature definitions for timing probes and the Darwin-only header shim. Repository lint passed against the bundled UVM 2020 sources. A paired simulation produced matching golden records, then detected a deliberately changed result.
- **2026-12-19 (Dual-simulator evidence)** Added ordered event checks and an optional independent oracle to `tools/dual_sim_run.py`. A zero exit needs a terminal record. UVM tests need a pass marker and clean error and fatal summaries. `make test-dual-sim` covers incomplete transcripts, duplicate evidence, conflicting payloads, timeouts and nonzero exits.
- **2026-12-19 (Public Migration onto `UVM-Examples`):** Filtered unpublished Track C manuscript drafts (`patterns/paper/05..08-*.md`, `2026-10-16-cfg-carveout-scope.md`, `sources/proposals/patterns-book/`) out of the public branch history (preserved in private `mayurkubavat/_DV-Libraries`), merged cleanly onto `UVM-Examples` `master` (`--allow-unrelated-histories`, zero force-push), preserved root Apache-2.0 `LICENSE` plus `examples/` and `projects/` in-place, and verified full `make vault patterns-check docs lint test`.
- **2026-12-19 (Dual-Sim Race Fixes):** Fixed 3 IEEE 1800-2023 §4.7 Active-region testbench races in `std_arb`, `std_mem`, and `std_irq` verified `MATCH_PASS` on both Verilator and SV++.
- **2026-12-19 (Patterns Lint & Uniform UVM NaturalDocs):** Eliminated mixed comment styles across all 36 `patterns/examples/` SV/SVH files (`after.sv`, `before.sv`, `_smoke`, `uvm_stub`), `libraries/std_perf/sv/std_perf_probes.sv`, and `libraries/dv_testkit/tests/toy/toy_top.sv`; verified `0` `svlang lint` errors and `0` NaturalDocs problems.
- **2026-12-19 (Naming, Lint, NaturalDocs & Dual-Sim):** Standardized vault markdown filenames (`moc-*`, `venue-*`, `lit-*`, `prop-*`, `pb-*`, `tpl-*`), deployed `.svlang-lint/config.py` (`preset = "all"` + style/naming rules), added `tools/lint_repo.py` and `tools/dual_sim_run.py`, and implemented Accellera UVM-style NaturalDocs across all libraries and tests.
