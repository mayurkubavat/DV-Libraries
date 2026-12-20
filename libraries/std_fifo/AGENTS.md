# std_fifo: Cycle-accurate synchronous FIFO protocol monitor and golden reference model

## Map
- `sv/std_fifo_pkg.sv`: Top-level FIFO verification package manifest.
- `sv/std_fifo_types.svh`: Read-latency mode enum `std_fifo_mode_e`, telemetry struct `std_fifo_stat_t`, and `CONTRACT`.
- `sv/std_fifo_item.svh`: Parameterized `std_fifo_item #(T)` sequence and analysis item (`do_copy`, `do_compare`, `convert2string`).
- `sv/std_fifo_ref.svh`: Cycle-accurate `std_fifo_ref #(T, DEPTH)` golden FIFO queue, pointer-wrap tracker, watermark evaluator, full push+pop, and empty bypass predictor.
- `sv/std_fifo_monitor.svh`: Passive `std_fifo_monitor #(T, DEPTH)` checking overflow, underflow, flag/count/watermark integrity, FWFT and registered read data integrity, and end-of-test drain.
- `sv/std_fifo_if.sv`: Pin-level `std_fifo_if #(T, DEPTH, CNT_W)` interface exposing `clk`, `rst_n`, `push`, `push_data`, `pop`, `pop_data`, `full`, `empty`, `almost_full`, `almost_empty`, and `count`.
- `tests/`: Verilator + UVM 2020.3.1 testbench verifying FWFT and registered-read RTL FIFOs across fill/drain, wrap-around, full simultaneous push+pop, empty cut-through bypass, warm reset, and negative fault injection.

## Commands
- `make docs`: Run `dv_docs.py` docstring and `CONTRACT` check.
- `make lint`: Run `uvmcheck` lint check.
- `make test`: Build and run Verilator + UVM 2020.3.1 verification suite (`UVM_HOME=$(HOME)/Tools/uvm-core/src`).

## Conventions
- SV-2012, 2-space indent, `timeunit 1ns; timeprecision 1ps;`, Accellera UVM BCL NaturalDocs docstrings.
- One class per `.svh` file matching the class name, zero `uvm_field_*` macros, and zero nested classes inside `std_fifo_if`.
- Keep `ifndef STD_FIFO_IF_SV` above the interface docstring block so `dv_docs.py` attaches the docstring to `std_fifo_if`.
