# std_credit: Synthesizable RTL credit interface and UVM credit pool library

## Map
- `sv/std_credit_if.sv`: Bindable SV-2012 multi-VC credit interface checking underflow, overflow, min-latency premature return, starvation, and EOT leaks with warm `!rst_n` re-arming.
- `sv/std_credit_pkg.sv`, `sv/std_credit*.svh`: Pure-SV single-pool (`std_credit_pool`) and multi-VC (`std_credit_vc_pool`) trackers plus UVM monitor/component adapters.
- `tests/`: Verilator RTL + 5 bug-mutant suite (`test_std_credit_if.sv`) and UVM 2020.3.1 testbench (`tests/uvm/test_std_credit_uvm.sv`).

## Commands
- `make test`: Run Verilator clean, warm-reset, dynamic-init, and 5 bug-mutant checks.
- `make uvm`: Run Verilator + UVM 2020.3.1 verification (`UVM_HOME=$(HOME)/Tools/uvm-core/src`).
- `make docs`: Run `dv_docs.py` docstring and `CONTRACT` audit.
- `make lint`: Run `uvmcheck` lint check.

## Conventions
- SV-2012, 2-space indent, `timeunit 1ns; timeprecision 1ps;`, Accellera UVM BCL NaturalDocs docstrings.
