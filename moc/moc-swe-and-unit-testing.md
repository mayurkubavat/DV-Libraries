---
id: moc-swe-and-unit-testing
type: moc
domain: [swe, testing, svunit, formal, ci, documentation]
tags: [moc, swe, unit-testing, ci]
---
# MOC — Software Engineering & Individually Provable Unit Testing

Treating DV libraries as production software with acyclic dependencies, contract documentation, automated static analysis, and a 4-tier proof pyramid.

## The 4-Tier Proof Pyramid

See [[pb-uvc-4-tier-proof-checklist]] for the full gate specification:
1. **Tier 1 — Isolated Unit Tests:** Fast-10s SVUnit / Verilator class & component tests using mocked/proxy interfaces ([[venue-sv-oop-svunit]]).
2. **Tier 2 — Cross-Language Golden Vectors (`.vec`):** Independent Python/C11 oracle generates edge-case vectors verified bit-for-bit against SV models (`libraries/dv_testkit/tools/dv_spec.py`).
3. **Tier 3 — Formal Proofs of Checkers & Protocol SVA:** Vacuity (cover reachability), soundness (clean on golden driver), and completeness (CEX on injected violation). See [[lit-checkers-sva]].
4. **Tier 4 — Negative / Mutation Testing:** Deliberately sabotage golden streams (drop/dup/flip/reorder/reset/leak) and assert the scoreboard or monitor fails with the **exact expected error ID** (prevents [[seq-test-that-cannot-fail]]).

## Repo Tooling & CI Gates

- **Documentation & Contract Verifier:** `libraries/dv_testkit/tools/dv_docs.py` (`make docs`) — checks NaturalDocs docstrings and `CONTRACT` clauses across all `std_*` libraries.
- **Static Analysis:** `svlang lint` (`make lint`) + `tools/check_vault.py` (`make vault`) enforcing zero `clocking` blocks and zero `modport` declarations.
- **Pattern & Citation Integrity:** `patterns/scripts/` (`make patterns-check`) — Verible syntax parsing of all `before.sv`/`after.sv` examples, YAML catalog schema checks, and BibTeX citation verification.
- **Dual-Simulator Verification (`svpp` + `verilator`):** [[pb-dual-simulator-verification]] + `tools/dual_sim_run.py` — runs SV++ and Verilator in parallel, compares outputs, and triages any divergence into SV++ issue, Verilator issue, or library bug.
- **AI Graph Index:** `tools/build_graph_index.py` (`make graph`) — emits machine-readable `graph.json`.

Back to [[moc-home]].
