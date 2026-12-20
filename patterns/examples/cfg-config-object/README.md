# Config Object per Agent

Entry: `catalog/cfg-config-object.md`. Smell removed: `catalog/cfg-stringly-config.md`.

`before.sv` configures one agent through five scalar `uvm_config_db` entries published on a
wildcard scope. Driver, monitor and agent each pull the keys they happen to need, so the same
value is looked up more than once and no single file states what the agent expects.

The `pipelined` key shows why that matters. The driver tests its `get` and assigns zero on
failure; the monitor discards the return value, leaving its own `pipelined` at the initializer of
one. Both read one while the environment publishes the key. Delete that `set` and the driver stops
pipelining while the monitor goes on checking pipelined traffic, with no message from either.

## Refactoring steps

1. **Introduce `bus_agent_cfg`.** Declare a `uvm_object` holding every knob the agent and its
   children read, and give each field the default the environment was setting. Defaults now live
   with the type, so a test that wants stock behaviour sets nothing.
2. **Replace the scalar `get` calls with one object `get`.** The agent fetches the handle once in
   its `build_phase`, fails loudly with `uvm_fatal` when nothing was published for it, and assigns
   the handle to `mon.cfg` and `drv.cfg` right after `create`. The children read fields directly,
   no longer touch the database, and each null-checks `cfg` at the top of its `build_phase`.
3. **Replace the wildcard `set` calls with one exact-scope `set`.** The environment builds the
   object, adjusts the fields it cares about, and publishes it at scope `"agt"` instead of `"*"`.
   Nothing below the agent matches a database key.

## Count

Five `set` calls and seven `get` calls become one `set` and one `get`.

## Tool notes

Both files parse under Verible and lint clean under Verilator, logged in `build/verilator.log`.
