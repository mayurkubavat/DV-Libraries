# std_perf: Standard RTL performance verification library

## Map
- `c/std_perf.c`, `c/dv_dpi_common.c`, `c/dv_dpi.h`: Hardened C11 DPI core (`libstd_perf.so`, dynamic registry + lazy HDR histograms, schema `"std_perf/1"`).
- `sv/std_perf_pkg.sv`, `sv/*.svh`: UVM BCL-styled SV metrics, transactions, QoS, credit pools, watches, snapshots, regions.
- `sv/std_perf_probes.sv`: Synthesizable/bindable AXI4, FIFO, Handshake, Arbiter, Class, and Timebase probes with warm `!rst_n` abort handling.
- `sv/std_perf_uvm_pkg.sv`: UVM BCL glue (`std_perf_subscriber`, `std_perf_component`, `std_perf_watchdog`).
- `tools/std_perf_diff.py`: Offline report checker, regression differ, seed merger, and CSV exporter.
- `tools/std_perf_html.py`: Zero-CDN standalone HTML5 + interactive SVG performance dashboard generator.
- `tools/std_perf_trend.py`: SQLite3 regression trend store (`ingest`), multi-commit HTML dashboard (`html`), and PR comment table (`markdown`).
- `tests/`: Verilator self-test, contract suite, UVM testbench, and Python tool unit tests.

## Commands
- `make lib`: Build `build/libstd_perf.so`.
- `make test`: Run Verilator self-test (includes warm `!rst_n` reset and >5000 `{k=v}` tag scaling tests).
- `make suite`: Run contract test suite across all metric classes and random cross-checks.
- `make uvm`: Run UVM component and subscriber verification (`UVM_HOME=$(HOME)/Tools/uvm-core/src`).
- `make pytest`: Run Python `unittest` suite for `std_perf_diff.py`, `std_perf_html.py`, and `std_perf_trend.py`.
- `make docs`: Check NaturalDocs / Python / C docstrings and `CONTRACT` sections via `dv_docs.py`.
- `make lint`: Run `uvmcheck` across `uvm_pkg.sv`, `std_perf_pkg.sv`, `std_perf_probes.sv`, and `std_perf_uvm_pkg.sv`.

## Conventions
- SV-2012, 2-space indent, `timeunit 1ns; timeprecision 1ps;` in every package and module, UVM BCL NaturalDocs headers.
- Plusargs use `+PERF_*` (`+PERF_REPORT=`, `+PERF_TRACE=`, `+PERF_BUDGET=`, `+PERF_WARMUP=`, `+PERF_DISABLE`); `uvm_config_db` keys use `"perf_*"` (`"perf_report"`, `"perf_budget"`, `"perf_roi_phase"`, `"perf_warn_only"`).

## Don'ts
- Never introduce `+dv_*` plusargs or fixed-size metric/histogram BSS arrays in `c/std_perf.c`.
- Never add external CDN `<script>` or `<link>` dependencies to `std_perf_html.py` or `std_perf_trend.py`.
