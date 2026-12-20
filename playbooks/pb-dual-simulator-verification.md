---
id: pb-dual-simulator-verification
type: playbook
domain: [simulation, svpp, verilator, differential-testing, ci]
house_rules_compliant: true
tags: [playbook, dual-sim, svpp, verilator, triage]
---
# Playbook — Dual-Simulator Verification (`svpp` + `verilator` in Parallel)

Run every SystemVerilog/UVM library test on **both `svpp` (SV++) and `verilator` in parallel** to catch simulator-specific quirks early, avoid accidental Verilator-only or SV++-only idioms, and surface real IEEE 1800-2023 bugs.

## Execution Protocol

1. **Launch both simulators in parallel** on the exact same RTL/UVM sources, include paths, defines, and `+UVM_TESTNAME` (use `tools/dual_sim_run.py` or parallel commands).
2. **Capture full outputs** from both runs (compile stderr/stdout, runtime log, exit code, `UVM_ERROR`/`UVM_FATAL` counts, and `UVM TEST PASSED` / `VEC ... PASSED` markers).
3. **Compare and classify** using the matrix below:

| `svpp` | `verilator` | Classification | Required AI Agent Action |
| :--- | :--- | :--- | :--- |
| **PASS** | **PASS** (matching checks) | `MATCH_PASS` | Verified clean on both simulators. |
| **PASS** | **PASS** (output diff) | `DIVERGENCE_OUTPUT_MISMATCH` | Flag diff; compare logs / `svpp diff-traces`; identify 4-state (`X`/`Z`), race, or event-ordering cause. |
| **FAIL** | **PASS** | `DIVERGENCE_SVPP_ONLY` | Flag immediately. Check IEEE 1800-2023 legality: distinguish **SV++ bug/gap** (report reproducer, do not silently weaken library code) vs **real SV bug Verilator ignored** (e.g. X-prop, strict typing, race). |
| **PASS** | **FAIL** | `DIVERGENCE_VERILATOR_ONLY` | Flag immediately. Distinguish **Verilator limitation** (e.g. `--timing`, class/UVM macro quirk, macOS DPI shim) vs **real SV bug SV++ missed**. |
| **FAIL** | **FAIL** (same cause) | `MATCH_FAIL` | Real library/testbench bug — fix source and re-run both in parallel. |
| **FAIL** | **FAIL** (different causes) | `DIVERGENCE_BOTH_FAIL` | Triage each simulator's failure separately before editing. |

## Reproducible gate

For a single test, use the same source list and stimulus for both tools. Pass the simulator commands directly so the gate sees full output. A build wrapper that filters out severity counts can make a UVM transcript incomplete.

For example, have the checker emit one `OBS` record per comparison followed by `OBS done fifo`. Put the ordered records in a reviewed JSON file such as `["OBS count 12", "OBS done fifo"]`. Then run

```bash
python3 tools/dual_sim_run.py --name fifo \
    --verilator-cmd "./obj_dir/Vfifo_tb" \
    --svpp-cmd "svpp --strict-time-limit --top fifo_tb fifo.sv fifo_tb.sv" \
    --expected-events fifo-events.json --json build/fifo-report.json
```

An empty transcript, duplicated terminal, changed payload or reordered record fails this check. The JSON report lists the events and reasons for each verdict. Without an expected sequence, the runner can compare both transcripts but cannot detect an identical incorrect value in both. If both commands fail, the runner returns `MATCH_FAIL_OR_BOTH_FAILED`. Inspect their diagnostics before assigning a shared cause.

## Triage Checklist (SV++ vs Verilator vs Library Bug)

- **Compile/Elab divergence:** Cross-check with `svlang lint` and `verible-verilog-syntax` against IEEE 1800-2023 rules.
- **Runtime / scheduling divergence:** Check NBA vs blocking races, `#0` / delta-cycle ordering, `fork...join_any` / `disable fork` scoping, and 4-state (`X`/`Z`) propagation (`verilator` defaults to 2-state optimization unless X-aware; `svpp` is native 4-state).
- **Waveform & driver-cone debug:** Use `svpp diagnose`, `svpp x-origin`, `svpp cone`, and `svpp diff-traces <vcd1> <vcd2>` to pinpoint the first diverging cycle.
- **Reporting rule:** Always report both simulator outcomes, exact failing commands/log excerpts, and your explicit attribution (`SV++ issue`, `Verilator issue`, or `Library/TB bug`).

## Related References

- [[moc-swe-and-unit-testing]]
- [[pb-uvc-4-tier-proof-checklist]]
- [[moc-home]]
