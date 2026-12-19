# std_uvm_probe: Zero-VPI typed whitebox RTL probe interface and UVM registry

## Map
- `sv/std_uvm_probe_pkg.sv`: Top-level UVM probe package manifest.
- `sv/std_uvm_probe_types.svh`: Hierarchical glob and `%m` scope helpers plus `CONTRACT`.
- `sv/std_uvm_probe_item.svh`: Parameterized `std_uvm_probe_item #(T)` sequence/analysis item (`do_copy`, `do_compare`, `convert2string`).
- `sv/std_uvm_probe_base.svh`: Type-erased `std_uvm_probe_base` handle for global discovery, telemetry, and EOT checks.
- `sv/std_uvm_probe.svh`: Parameterized `std_uvm_probe #(T)` providing typed `get`/`find`, event-driven `wait_change` / `wait_value`, and `uvm_analysis_port`.
- `sv/std_uvm_probe_registry.svh`: Hierarchical glob registry (`get_base`, `find_base`, `count`, `check_no_x`, `report`).
- `sv/std_uvm_probe_if.sv`: Bindable SV-2012 `std_uvm_probe_if #(T)` interface registering before `build_phase` with zero DPI/C or VPI overhead.
- `tests/`: Verilator + UVM 2020.3.1 testbench covering signed enums, packed structs, multi-tile globs, warm reset, timeouts, stuck/X detection, and subscriber streaming.

## Commands
- `make docs`: Run `dv_docs.py` docstring and `CONTRACT` check.
- `make lint`: Run `uvmcheck` lint check.
- `make test`: Build and run Verilator + UVM 2020.3.1 verification suite (`UVM_HOME=$(HOME)/Tools/uvm-core/src`).

## Conventions
- SV-2012, 2-space indent, `timeunit 1ns; timeprecision 1ps;`, Accellera UVM BCL NaturalDocs docstrings.
- Zero DPI-C, zero VPI (`+acc`) penalty, and zero custom `+dv_*` plusarg switches.
- Keep `std_uvm_probe #(T)` in `std_uvm_probe_pkg` (never declare a nested class inside `std_uvm_probe_if` or use `->>`, which break multi-instance isolation and event firing in Verilator 5.052).
