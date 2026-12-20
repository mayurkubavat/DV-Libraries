# std_mem: Sparse 64-bit memory model and cycle-accurate synchronous SRAM monitor

## Map
- `sv/std_mem_pkg.sv`: Top-level memory and SRAM verification package manifest.
- `sv/std_mem_types.svh`: Topology enum `std_sram_type_e`, initialization policy `std_mem_init_e`, hazard policy `std_sram_hazard_e`, `std_sram_stat_t`, and `CONTRACT`.
- `sv/std_mem_item.svh`: Parameterized `std_mem_item #(ADDR_W, DATA_W, STRB_W)` sequence and analysis item (`do_copy`, `do_compare`, `convert2string`).
- `sv/std_mem_model.svh`: Sparse 64-bit word-indexed `std_mem_model #(DATA_W, STRB_W)` with byte-lane validity, deterministic `INIT_SEED` hashing, poison tracking, and hex backdoor `dump_memh`/`load_memh`.
- `sv/std_sram_monitor.svh`: Passive `std_sram_monitor #(ADDR_W, DATA_W, STRB_W)` checking control X, port roles (`1RW`, `1R1W`, `2RW`), write-write collisions, read-write hazards (`HAZARD_ERROR`, `READ_FIRST`, `WRITE_FIRST`), uninitialized reads, and pipelined read data equality.
- `sv/std_sram_if.sv`: Dual-port synchronous SRAM pin interface `std_sram_if #(ADDR_W, DATA_W, STRB_W)` supporting `1RW`, `1R1W`, and `2RW`.
- `tests/`: Verilator + UVM 2020.3.1 testbench covering sparse 64-bit `std_mem_model`, synthesizable `1RW` (1-cycle) and `1R1W` (2-cycle `WRITE_FIRST`) RTL SRAM macros, and all six protocol fault checks.

## Commands
- `make docs`: Run `dv_docs.py` docstring and `CONTRACT` check.
- `make lint`: Run `uvmcheck` lint check.
- `make test`: Build and run Verilator + UVM 2020.3.1 verification suite (`UVM_HOME=$(HOME)/Tools/uvm-core/src`).

## Conventions
- SV-2012, 2-space indent, `timeunit 1ns; timeprecision 1ps;`, Accellera UVM BCL NaturalDocs docstrings.
- One class per `.svh` file matching the class name, zero `uvm_field_*` macros, and zero nested classes inside `std_sram_if`.
- Keep `ifndef STD_SRAM_IF_SV` above the interface docstring block so `dv_docs.py` attaches the docstring to `std_sram_if`.
- Pass `.STRB_W(...)` explicitly when instantiating `std_sram_if` in Verilator so virtual-interface specialization matches `std_sram_monitor #(ADDR_W, DATA_W, STRB_W)`.
