# std_arb: Cycle-accurate arbiter protocol monitor and reference predictor

## Map
- `sv/std_arb_pkg.sv`: Top-level arbiter verification package manifest.
- `sv/std_arb_types.svh`: Policy enum `std_arb_policy_e`, per-port stats struct, and `CONTRACT`.
- `sv/std_arb_item.svh`: Parameterized `std_arb_item #(N)` sequence and analysis item (`do_copy`, `do_compare`, `convert2string`).
- `sv/std_arb_ref.svh`: Cycle-accurate `std_arb_ref #(N)` predictor for `STD_ARB_ROUND_ROBIN`, `STD_ARB_STRICT_PRI`, and `STD_ARB_WEIGHTED_RR`.
- `sv/std_arb_monitor.svh`: Passive `std_arb_monitor #(N)` checking one-hot grant, unrequested grant, work conservation, starvation, and reference prediction.
- `sv/std_arb_if.sv`: Pin-level `std_arb_if #(N)` interface exposing `clk`, `rst_n`, `req`, `gnt`, and `ready`.
- `tests/`: Verilator + UVM 2020.3.1 testbench covering round-robin, weighted round-robin, strict priority, stall handshakes, warm reset, and faulty arbiter checks.

## Commands
- `make docs`: Run `dv_docs.py` docstring and `CONTRACT` check.
- `make lint`: Run `uvmcheck` lint check.
- `make test`: Build and run Verilator + UVM 2020.3.1 verification suite (`UVM_HOME=$(HOME)/Tools/uvm-core/src`).

## Conventions
- SV-2012, 2-space indent, `timeunit 1ns; timeprecision 1ps;`, Accellera UVM BCL NaturalDocs docstrings.
- One class per `.svh` file matching the class name, zero `uvm_field_*` macros, and zero nested classes inside `std_arb_if`.
- Keep `ifndef STD_ARB_IF_SV` above the interface docstring block so `dv_docs.py` attaches the docstring to `std_arb_if`.
