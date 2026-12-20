---
id: pb-diagnose-sim-bottleneck
type: playbook
domain: [performance, simulation, profiling, uvm]
house_rules_compliant: true
tags: [playbook, performance, profiling, uvm]
---
# Playbook — Diagnosing & Fixing Simulation Performance Bottlenecks

Run a simulator CPU/memory profile first (`-simprofile` / `-profile` / Verilator `--prof-cfuncs`), then match the top hotspots against this ordered checklist.

## Triage Checklist (Highest ROI First)

1. **UVM BCL Hotspots**
   - *Symptom:* High time in `uvm_object::copy/compare/print/pack` or `__m_uvm_field_automation`.
   - *Fix:* Remove `` `uvm_field_* `` macros from transactions; implement explicit `do_copy`, `do_compare`, and `convert2string` ([[venue-siemens-verification-horizons]]).
   - *Symptom:* High time in `uvm_objection::raise_objection` / `drop_objection` or `uvm_pool` / `uvm_config_db`.
   - *Fix:* Hoist objections to test/phase level + heartbeat watchdog ([libraries/std_uvm](../libraries/std_uvm/README.md)); cache config handles in `build_phase` instead of calling `uvm_config_db::get()` during `run_phase` ([[cfg-service-locator]]).
   - *Symptom:* High string allocation (`$sformatf`) even at `UVM_LOW`.
   - *Fix:* Guard formatting behind `` `uvm_info `` verbosity macros or `uvm_report_enabled(...)`.
2. **Constraint Solver Hotspots**
   - *Symptom:* High time in `randomize()` / SMT constraint solver.
   - *Fix:* Split monolithic objects into small composable [[fnd-constraint-policy]] classes; avoid `unique` or quadratic `foreach` constraints over large arrays; prefer procedural post-randomization for bulk payload fill.
3. **Coverage & Observability Overhead**
   - *Symptom:* Simulation slows 2–5x with coverage or whitebox probing enabled.
   - *Fix:* Replace clock-edge covergroup sampling with event-gated `cg.sample()`; replace VPI/`+acc` probes with zero-VPI `bind` probes ([libraries/std_uvm_probe](../libraries/std_uvm_probe/README.md)).
4. **DPI-C & Process Overhead**
   - *Symptom:* Heavy SV↔C call frequency or thousands of live `fork...join_none` threads.
   - *Fix:* Batch DPI-C calls per frame/burst instead of per cycle; bound worker threads or replace per-packet threads with an FSM / queue worker.
5. **Telemetry & Regression Tracking**
   - Instrument bandwidth, latency, and wall-clock regressions using [libraries/std_perf](../libraries/std_perf/README.md) (`std_perf_trend.py` / `std_perf_diff.py`).

Back to [[moc-sim-performance]].
