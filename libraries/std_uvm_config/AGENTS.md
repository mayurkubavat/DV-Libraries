# std_uvm_config: Type-safe UVM configuration and plusargs

## Map
- `sv/std_uvm_plusarg_pkg.sv`, `sv/std_uvm_plusarg*.svh`: Type-safe plusargs (`std_uvm_plusarg#(T)::get`, `std_uvm_plusarg_enum#(E)::get`, unknown `+` flag detection via `check_unknown`).
- `sv/std_uvm_config_pkg.sv`, `sv/std_uvm_config*.svh`: Safe `+uvm_set_config_int` / `+uvm_set_config_string` field collector (`std_uvm_config`, `std_uvm_config_collector`, `std_uvm_config_db#(T)`).
- `tests/`: Verilator + UVM 2020.3.1 testbench covering positive and negative override scenarios.

## Commands
- `make test`: Build and run all 8 positive/negative UVM verification scenarios (`UVM_HOME=$(HOME)/Tools/uvm-core/src`).
- `make docs`: Run `dv_docs.py` docstring and `CONTRACT` audit.

## Conventions
- SV-2012, 2-space indent, `timeunit 1ns; timeprecision 1ps;`, Accellera UVM BCL NaturalDocs docstrings.
- Standard UVM CLI flags (`+uvm_set_config_int`, `+uvm_set_config_string`) with zero custom `+dv_*` dialect.
