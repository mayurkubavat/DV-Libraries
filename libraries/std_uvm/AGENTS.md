# std_uvm: Thin UVM base test, environment, heartbeat, and sequence runner

## Map
- `sv/std_uvm_pkg.sv`: Package manifest importing `uvm_pkg`, `std_uvm_plusarg_pkg`, and `std_uvm_config_pkg`.
- `sv/std_uvm_heartbeat.svh`: Scoped phase-aware `uvm_heartbeat` wrapper (`+UVM_HB_WINDOW=`).
- `sv/std_uvm_sequence_runner.svh`: `+UVM_SEQUENCE=seq_a;seq_b|seq_c` factory sequence chain/parallel runner.
- `sv/std_uvm_virtual_sequence.svh`, `sv/std_uvm_env.svh`, `sv/std_uvm_test.svh`: Thin base classes with EOT config audit and `sim_summary.json` emission.
- `tests/`: Verilator + UVM 2020.3.1 testbench covering sequence chaining, heartbeat pass/timeout, and unknown sequence handling.

## Commands
- `make test`: Build and run all 4 UVM testbench scenarios (`UVM_HOME=$(HOME)/Tools/uvm-core/src`).
- `make docs`: Run `dv_docs.py` docstring and `CONTRACT` audit.

## Conventions
- SV-2012, 2-space indent, `timeunit 1ns; timeprecision 1ps;`, Accellera UVM BCL NaturalDocs docstrings.
