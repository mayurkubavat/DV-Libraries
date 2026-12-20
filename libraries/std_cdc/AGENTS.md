# std_cdc: Asynchronous clock-domain crossing (CDC) synchronizer and MCP verification library

## Map
- `sv/std_cdc_pkg.sv`: Top-level CDC verification package manifest.
- `sv/std_cdc_types.svh`: Synchronizer and MCP mode enums (`std_cdc_sync_mode_e`, `std_cdc_mcp_mode_e`) and normative `CONTRACT`.
- `sv/std_cdc_item.svh`: Parameterized `std_cdc_item #(W)` sequence and analysis item (`data`, `launch_time_ns`, `capture_time_ns`, `src_hold_cycles`).
- `sv/std_cdc_sync_monitor.svh`: Dual-clock passive `std_cdc_sync_monitor #(W, STAGES)` checking single-bit/Gray transitions, glitch pulses, X propagation, and metastability skew telemetry.
- `sv/std_cdc_mcp_monitor.svh`: Dual-clock passive `std_cdc_mcp_monitor #(W)` checking 4-phase and 2-phase multi-cycle path handshakes, payload stability, and destination capture integrity.
- `sv/std_cdc_sync_if.sv`: Dual-clock `std_cdc_sync_if #(W, STAGES)` interface with optional LFSR-driven `STAGES`/`STAGES+1` per-bit metastability jitter model.
- `sv/std_cdc_mcp_if.sv`: Dual-clock `std_cdc_mcp_if #(W)` pin interface for 4-phase and 2-phase toggle MCP crossings.
- `tests/`: Verilator + UVM 2020.3.1 testbench with irrational asynchronous clock ratios, Binary-to-Gray jitter proof, 4-phase/2-phase RTL MCP crossings, and negative fault injection.

## Commands
- `make docs`: Run `dv_docs.py` docstring and `CONTRACT` check.
- `make lint`: Run `uvmcheck` lint check.
- `make test`: Build and run Verilator + UVM 2020.3.1 verification suite (`UVM_HOME=$(HOME)/Tools/uvm-core/src`).

## Conventions
- SV-2012, 2-space indent, `timeunit 1ns; timeprecision 1ps;`, Accellera UVM BCL NaturalDocs docstrings.
- One class per `.svh` file matching the class name, zero `uvm_field_*` macros, and zero nested classes inside `std_cdc_sync_if` or `std_cdc_mcp_if`.
- Keep `ifndef` guards above interface docstring blocks so `dv_docs.py` attaches docstrings to `std_cdc_sync_if` and `std_cdc_mcp_if`.
- Never assign task `output` arguments inside `fork` blocks (Verilator 5.052 coroutine rule).
