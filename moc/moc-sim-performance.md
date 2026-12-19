---
id: moc-sim-performance
type: moc
domain: [performance, simulation, profiling, dpi]
tags: [moc, performance, simulation]
---
# MOC — Simulation Performance & Telemetry Engineering

Evidence-driven guidelines for eliminating UVM, constraint-solver, coverage, DPI-C, and compile-time bottlenecks.

## Core Bottleneck Families

1. **UVM BCL Overhead:** `` `uvm_field_* `` macros vs hand-written `do_copy`/`do_compare`/`convert2string` ([[venue-siemens-verification-horizons]]), per-transaction `raise_objection`/`drop_objection` thrashing, wildcard `uvm_config_db::get()` inside run-time loops, eager `$sformatf` before verbosity filtering.
2. **SystemVerilog Solver & Data Structures:** Monolithic `randomize()` calls vs composable [[fnd-constraint-policy]] objects, `unique`/wide `foreach` over large dynamic arrays, unbounded `fork...join_none` processes, associative-array hashing in inner loops.
3. **Boundary & Observability Costs:** Replacing VPI/`+acc` force/probe hooks with zero-VPI `bind` interfaces ([libraries/std_uvm_probe](../libraries/std_uvm_probe/README.md)), DPI-C burst batching, event-gated covergroup sampling, save/restore past slow boot.
4. **Compile-Time Performance:** Acyclic package DAGs, splitting monolithic `tb_pkg` compilation units.

## Production Telemetry Library

- **[libraries/std_perf](../libraries/std_perf/README.md):** Latency histograms, Little's Law occupancy/bandwidth/rate monitors, budget checker, and zero-CDN interactive HTML5 & SQLite regression trend dashboards (`std_perf_html.py`, `std_perf_diff.py`, `std_perf_trend.py`).

## Playbooks & Sources

- [[pb-diagnose-sim-bottleneck]] — Triage workflow from profiler hotspots to concrete refactors
- [[venue-siemens-verification-horizons]] — Adam Erickson (*Macros Evil*), Rich Edelman & Chris Spear (*Stop Hitting Your Brother*), Hans van der Schoot (Dual-Top acceleration)

Back to [[moc-home]].
