---
id: moc-home
type: moc
tags: [moc, dv-libraries, home]
---
# DV-Libraries — Home

Master Obsidian & AI knowledge hub for Design Verification methodologies, OOP/UVM patterns, reusable SV-2012/UVM/C11 libraries, simulation performance engineering, 3rd-party VIP integration, and unit-provable verification software.

## Maps of Content (Pillars)

1. [[moc-oop-design-patterns]] — GoF & SV-2012/2023 idioms, composition, policy classes, interface-class roles, shallow hierarchies
2. [[moc-configuration-and-wiring]] — Typed validated configs, abstract BFMs, zero-VPI probing, eliminating `uvm_config_db` sprawl
3. [[moc-uvc-and-vip-integration]] — Reusable agent/sequence architecture, 13 production `std_*` libraries, 3rd-party VIP wrapping & reset
4. [[moc-sim-performance]] — Macro costs, objection discipline, solver hotspots, DPI batching, latency/throughput telemetry
5. [[moc-swe-and-unit-testing]] — 4-tier proof pyramid (SVUnit, `.vec` vectors, formal checkers, mutation proofs), contract docs, static lint
6. [[moc-literature-index]] — DVCon, Sunburst/Paradigm Works, Verilab, Siemens Verification Horizons, SNUG, SVUnit & BibTeX

## AI-Executable Playbooks

- [[pb-wrap-third-party-vip]] — Anti-Corruption Wrapper, TLM Adapter, Canary Upgrade Suite, Power/Reset shims
- [[pb-choose-reset-strategy]] — On-the-fly reset decision tree across drivers, sequencers, monitors, scoreboards, SVA
- [[pb-diagnose-sim-bottleneck]] — Systematic UVM, solver, coverage, DPI, and compile-time triage
- [[pb-uvc-4-tier-proof-checklist]] — Isolated SVUnit, golden `.vec` vectors, formal checker vacuity/soundness, negative mutation tests
- [[pb-dual-simulator-verification]] — Parallel `svpp` + `verilator` execution and divergence triage matrix

## Classic UVM Examples & Protocol Testbenches

Preserved in-place from `UVM-Examples`:

- [`examples/`](../examples/) — `uvm_barrier`, `uvm_heartbeat`, `uvm_report_catcher`
- [`projects/`](../projects/) — `ahb2_uvm_tb`, `ahb_apb_bridge_uvm_tb`, `apb2_uvm_tb`, `reusable_tb_env`, `sha3_uvm_tb`, `spi_uvm_tb`

## Non-Negotiable House Rules

- **Zero `clocking` blocks** and **zero `modport` declarations** anywhere in RTL, interfaces, or UVM testbenches. Drive/sample plain `interface` signals directly on `@(posedge vif.clk)` with `<=` and explicit module port lists / typed structs.
- Enforced automatically by `make vault` (`tools/check_vault.py`) and `make lint` (`svlang lint`).
