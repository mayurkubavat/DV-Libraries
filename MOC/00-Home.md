---
id: moc-home
type: moc
tags: [moc, dv-libraries, home]
---
# DV-Libraries — Home

Master Obsidian & AI knowledge hub for Design Verification methodologies, OOP/UVM patterns, reusable SV-2012/UVM/C11 libraries, simulation performance engineering, 3rd-party VIP integration, and unit-provable verification software.

## Maps of Content (Pillars)

1. [[MOC-OOP-Design-Patterns]] — GoF & SV-2012/2023 idioms, composition, policy classes, interface-class roles, shallow hierarchies
2. [[MOC-Configuration-and-Wiring]] — Typed validated configs, abstract BFMs, zero-VPI probing, eliminating `uvm_config_db` sprawl
3. [[MOC-UVC-and-VIP-Integration]] — Reusable agent/sequence architecture, 13 production `std_*` libraries, 3rd-party VIP wrapping & reset
4. [[MOC-Sim-Performance]] — Macro costs, objection discipline, solver hotspots, DPI batching, latency/throughput telemetry
5. [[MOC-SWE-and-Unit-Testing]] — 4-tier proof pyramid (SVUnit, `.vec` vectors, formal checkers, mutation proofs), contract docs, static lint
6. [[MOC-Literature-Index]] — DVCon, Sunburst/Paradigm Works, Verilab, Siemens Verification Horizons, SNUG, SVUnit & BibTeX

## AI-Executable Playbooks

- [[wrap-third-party-vip]] — Anti-Corruption Wrapper, TLM Adapter, Canary Upgrade Suite, Power/Reset shims
- [[choose-reset-strategy]] — On-the-fly reset decision tree across drivers, sequencers, monitors, scoreboards, SVA
- [[diagnose-sim-bottleneck]] — Systematic UVM, solver, coverage, DPI, and compile-time triage
- [[uvc-4-tier-proof-checklist]] — Isolated SVUnit, golden `.vec` vectors, formal checker vacuity/soundness, negative mutation tests

## Non-Negotiable House Rules

- **Zero `clocking` blocks** and **zero `modport` declarations** anywhere in RTL, interfaces, or UVM testbenches. Drive/sample plain `interface` signals directly on `@(posedge vif.clk)` with `<=` and explicit module port lists / typed structs.
- Enforced automatically by `make vault` (`tools/check_vault.py`) and `make lint` (`svlang lint`).
