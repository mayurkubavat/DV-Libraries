# std_irq: Cycle-accurate interrupt controller monitor and W1C race predictor

## Map
- `sv/std_irq_pkg.sv`: Top-level interrupt controller verification package manifest.
- `sv/std_irq_types.svh`: Source mode, W1C race priority, output aggregation mode, event enums, per-vector telemetry struct, and `CONTRACT`.
- `sv/std_irq_item.svh`: Parameterized `std_irq_item #(N)` sequence and analysis item (`do_copy`, `do_compare`, `convert2string`).
- `sv/std_irq_ref.svh`: Cycle-accurate `std_irq_ref #(N)` predictor for sticky W1C/W1S and raw-level vectors, race priority, mask polarity, and level/MSI output modes.
- `sv/std_irq_monitor.svh`: Passive `std_irq_monitor #(N)` checking X propagation, lost-interrupt W1C races (`STD_IRQ_RACE_LOST`), status/pending/output accuracy, and ISR service timeouts.
- `sv/std_irq_if.sv`: Pin-level `std_irq_if #(N)` interface exposing hardware triggers, software W1C/W1S strobes, mask, status, pending, and `irq_out`.
- `tests/`: Verilator + UVM 2020.3.1 testbench covering 16-vector mixed sticky/level RTL interrupt controllers, randomized ISR responder, same-cycle W1C races, and negative fault injection.

## Commands
- `make docs`: Run `dv_docs.py` docstring and `CONTRACT` check.
- `make lint`: Run `uvmcheck` lint check.
- `make test`: Build and run Verilator + UVM 2020.3.1 verification suite (`UVM_HOME=$(HOME)/Tools/uvm-core/src`).

## Conventions
- SV-2012, 2-space indent, `timeunit 1ns; timeprecision 1ps;`, Accellera UVM BCL NaturalDocs docstrings.
- One class per `.svh` file matching the class name, zero `uvm_field_*` macros, and zero nested classes inside `std_irq_if`.
- Keep `ifndef STD_IRQ_IF_SV` above the interface docstring block so `dv_docs.py` attaches the docstring to `std_irq_if`.
