---
id: pb-uvc-4-tier-proof-checklist
type: playbook
domain: [testing, svunit, formal, mutation, quality]
house_rules_compliant: true
tags: [playbook, testing, svunit, formal, mutation]
---
# Playbook — 4-Tier Individually Provable Unit Test Checklist for DV Libraries

A verification component that has only been run against a passing RTL design is unverified — it can silently mask real silicon bugs ([[seq-test-that-cannot-fail]]). Every reusable library in `libraries/` should clear all applicable tiers below:

## Tier 1 — Isolated Unit Tests (<10s Feedback Loop)
- [ ] Pure SV/UVM models (`*_ref`, `*_pool`, `*_tracker`, codecs, policies) compile and run standalone in SVUnit or lightweight Verilator+UVM harnesses without full DUT dependencies.
- [ ] All pin-level interfaces are mockable via abstract BFM/proxy or loopback harness ([[cfg-abstract-bfm]]).
- [ ] Deterministic seed execution and clean `UVM TEST PASSED` / zero-error exit gate.

## Tier 2 — Cross-Language Golden Vector Suites (`.vec`)
- [ ] For algorithmic blocks (ECC/CRC, arbiters, FIFOs, credit math, sparse memory, interrupt priority), generate edge-case vectors from an independent Python/C11 oracle (`libraries/dv_testkit/tools/dv_spec.py`).
- [ ] Verify bit-for-bit equality between the independent oracle and the SystemVerilog library implementation.

## Tier 3 — Formal Proofs of Protocol Checkers & SVA
- [ ] **Vacuity:** Every assertion antecedent has a reachable `cover property` proving the assertion can actually fire.
- [ ] **Soundness:** Running formal against a minimal legal driver/stub proves zero false positives.
- [ ] **Completeness:** Injecting protocol violations produces a concrete counterexample (CEX) from the checker.

## Tier 4 — Negative / Mutation Proofs (Saboteur Tests)
- [ ] Explicitly sabotage golden stimulus/streams and assert the monitor/scoreboard **fails with the exact expected error ID**:
  - Dropped transaction / EOT leak
  - Duplicated tag or phantom completion
  - Single-bit data corruption / parity / CRC flip
  - Illegal out-of-order completion or credit overflow/underflow
  - Mid-burst on-the-fly reset corner ([[pb-choose-reset-strategy]])

## Static & Contract Documentation Gates
- [ ] `make docs` (`dv_docs.py`): 0 missing docstrings or `CONTRACT` clause gaps.
- [ ] `make lint` (`svlang lint`): 0 lint errors.
- [ ] `make vault` (`tools/check_vault.py`): 0 broken wikilinks, 0 `clocking` blocks, 0 `modport` declarations.

Back to [[moc-swe-and-unit-testing]].
