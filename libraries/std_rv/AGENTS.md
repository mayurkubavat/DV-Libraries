# std_rv: Parameterized SV-2012 ready/valid interface and UVM verification agent

## Map
- `sv/std_rv_if.sv`: Parameterized SV-2012 `std_rv_if #(T)` ready/valid interface (`valid`, `ready`, `data`).
- `sv/std_rv_pkg.sv`: Top-level `std_rv_pkg` package importing `uvm_pkg` and `std_uvm_pkg`.
- `sv/std_rv_types.svh`: Role, source-bubble, and sink-backpressure enums plus `CONTRACT` specification.
- `sv/std_rv_item.svh`: Parameterized `std_rv_item #(T)` sequence/analysis item (`do_copy`, `do_compare`, `convert2string`).
- `sv/std_rv_cfg.svh`: Parameterized `std_rv_cfg #(T)` agent configuration object (`vif`, modes, stall bounds, checks, heartbeat).
- `sv/std_rv_source_driver.svh`: Reset-aware `std_rv_source_driver #(T)` holding `valid`/`data` stable until `ready` and aborting cleanly on warm `!rst_n`.
- `sv/std_rv_sink_driver.svh`: Reset-aware `std_rv_sink_driver #(T)` backpressure responder (`ALWAYS_READY`, `RANDOM_READY`, `PERIODIC_STALL`, `LONG_STALL`).
- `sv/std_rv_monitor.svh`: Passive `std_rv_monitor #(T)` with `ap`, protocol checks (`STD_RV_STABLE`, `STD_RV_X`, `STD_RV_MAX_STALL`), `std_uvm_heartbeat` ping, and counters.
- `sv/std_rv_agent.svh`: Standard `std_rv_agent #(T)` wiring `m_seqr`, `m_src_drv`, `m_snk_drv`, and `m_mon` with pass-through `ap`.
- `tests/`: Verilator 5.052 + UVM 2020.3.1 testbench over a 2-stage RTL skid-buffer pipeline (`test_std_rv.sv`, `uvm_dpi_verilator.cc`).

## Commands
- `make docs`: Run `dv_docs.py` docstring and `CONTRACT` audit.
- `make lint`: Run `uvmcheck` lint check.
- `make test`: Build and run Verilator 5.052 + UVM 2020.3.1 verification suite (`UVM_HOME=$(HOME)/Tools/uvm-core/src`).
- `make all`: Run `docs`, `lint`, and `test`.

## Conventions
- SV-2012, 2-space indent, `timeunit 1ns; timeprecision 1ps;`, Accellera UVM BCL NaturalDocs docstrings.
- Zero `uvm_field_*` macros, zero nested classes inside `std_rv_if`, zero `->>`, and zero `output` task arguments written inside `fork` blocks.
