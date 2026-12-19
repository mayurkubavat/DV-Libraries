# Single-Responsibility Agent

Entry: `catalog/agt-single-responsibility.md`. Smell removed: `catalog/agt-driver-that-checks.md`.

`before.sv` is a SPI agent whose driver does four jobs. Beyond its constructor and `build_phase`,
`spi_driver` defines `drive`, which shifts a byte onto the pins, `check`, which compares the
read-back against an expected queue the driver fills itself, `count`, which tallies reads, writes
and mismatches, and `report_phase`, which prints the tally. `spi_agent` holds a driver and no
monitor and never reads `is_active`, so the checking and the counting exist only while the driver
is built.

## Refactoring steps

1. **Extract observation into a monitor.** `spi_monitor` samples the same pins, rebuilds the
   transfer into a `spi_item` and publishes it on a `uvm_analysis_port#(spi_item)`. It assigns
   nothing to `vif`.
2. **Move the compare into a subscriber.** `spi_scoreboard` extends `uvm_component`, holds a
   `uvm_analysis_imp#(spi_item, spi_scoreboard)` and keeps the expected queue. Its `write` runs on
   whatever publishes a `spi_item`.
3. **Delete the driver's counters and report.** The three counters and `report_phase` are deleted
   outright; nothing on the after side replaces them.
4. **Read `is_active`.** The agent builds the monitor unconditionally and the driver only under
   `UVM_ACTIVE`.

## Count

`spi_driver` goes from four methods beyond its constructor and `build_phase` to one, and from 45
lines to 16. The file goes from three classes to five.

## Tool notes

Both sides parse under Verible and lint clean under Verilator 5.052 on the first run. The stub's
`uvm_analysis_port` has no `connect` method, so `after.sv` names `mon.ap.connect(sb.imp)` in a
comment and demonstrates publication through `ap.write(it)`, which is the half that compiles.
Neither side writes a sequencer: it belongs beside the driver in the active branch and costs lines
the 80-line ceiling does not have.
