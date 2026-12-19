# Passive Monitor

Entry: `catalog/agt-passive-monitor.md`. Smell removed: `catalog/agt-monitor-that-drives.md`.

`before.sv` is an I2C-like agent whose monitor answers the bus. `i2c_monitor` decodes the address
phase and publishes an `i2c_item`, then makes three assignments to state it does not own: two to
`vif.ack_n` and one to `i2c_cfg.ready`, the shared field `i2c_driver` waits on. `i2c_agent` builds
both and never reads `is_active`.

## Refactoring steps

1. **Find every write in the monitor.** The three marked `SMELL` leave it.
2. **Move the pin writes into a responder.** `i2c_responder` holds a
   `uvm_analysis_imp#(i2c_item, i2c_responder)` and is the only class in `after.sv` that writes the
   interface.
3. **Replace the shared flag with a field of the responder.** `i2c_cfg` disappears. `addressed` is
   set by the responder's `write` and cleared by its `run_phase`.
4. **Connect the port.** `i2c_agent.connect_phase` calls `mon.ap.connect(rsp.imp)` when active.
5. **Add the second observer.** `i2c_env` builds a second `i2c_agent`, passive, so a second
   `i2c_monitor` samples the same pins with no responder.

## Count

The monitor goes from three assignments outside itself to none. Both sides hold five classes:
`i2c_cfg` disappears, `i2c_env` appears. `before.sv` is 72 lines, `after.sv` 79.

## Tool notes

Both sides parse under Verible and lint clean under Verilator 5.052 on the first run. This example
adds `connect` to the stub's `uvm_analysis_port` and a common `uvm_port_base`, so
`mon.ap.connect(rsp.imp)` compiles here rather than sitting in a comment as in earlier examples.

The responder waits on a `bit` flag rather than a SystemVerilog `event`: a named event trigger
wakes only processes already blocked on it, so a transfer arriving mid-response would be missed.

`i2c_env` sets `soc_agt.is_active` by assignment after `create`, not through `uvm_config_db`: the
stub keys a `set` by the instance name given and a `get` by the empty name the child passes, so the
idiomatic call finds nothing. It still works, because UVM builds top down.
