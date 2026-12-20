# std_tag: Event-driven tag allocator and out-of-order reorder buffer tracker

## Map
- `sv/std_tag_pkg.sv`: Top-level transaction tag and ROB verification package manifest.
- `sv/std_tag_types.svh`: Tag identifier `std_tag_id_t`, retirement order `std_tag_order_e`, and `CONTRACT`.
- `sv/std_tag_pool.svh`: Parameterized `std_tag_pool #(WIDTH)` providing non-blocking `try_alloc`, zero-polling blocking `alloc`, double-free checking `free`, and warm `reset`.
- `sv/std_rob_tracker.svh`: Parameterized `std_rob_tracker #(REQ_T, RSP_T)` tracking unique or per-ID FIFO tags, OoO or in-order retirement, phantom completions, stalled tag timeouts, and EOT tag leaks.
- `tests/`: Verilator + UVM 2020.3.1 testbench covering concurrent tag contention, immediate wakeup on `free` and `reset`, OoO and AXI multi-ID retirement, duplicate/phantom/order/timeout/leak errors, and warm reset.

## Commands
- `make docs`: Run `dv_docs.py` docstring and `CONTRACT` check.
- `make lint`: Run `uvmcheck` lint check.
- `make test`: Build and run Verilator + UVM 2020.3.1 verification suite (`UVM_HOME=$(HOME)/Tools/uvm-core/src`).

## Conventions
- SV-2012, 2-space indent, `timeunit 1ns; timeprecision 1ps;`, Accellera UVM BCL NaturalDocs docstrings.
- One class per `.svh` file matching the class name and `extern` out-of-block method implementations.
- Keep `output` task formals outside `fork` blocks for IEEE 1800-2023 13.2.2 and Verilator 5.052 `--timing` compliance.
