# Interface-Class Role Contract

Entry: `catalog/fnd-interface-class-role.md`. Smell removed:
`catalog/fnd-bloated-base-class.md`.

`before.sv` gives every component in the bench one parent, `tb_component_base`, because the bench
needs to reset everything, dump everything and clock everything from one place. The base carries
`on_reset()`, `dump()` and `tick()` with empty defaults, and `tb_registry` holds a single queue
typed as the base, so each of its three loops reaches every member.

Three components extend the base and write out all three methods each. Four of those nine
overrides do nothing: the driver stubs `dump()`, the monitor stubs `tick()`, and the scoreboard
stubs both `on_reset()` and `tick()`. Extending the base also spends the one parent slot the
language allows, so `pkt_driver` cannot also extend `uvm_driver#(REQ)`.

## Refactoring steps

1. **One interface class per role.** `resettable`, `dumpable` and `clockable` each declare one pure
   virtual method and nothing else.
2. **Implement only the roles played.** Each component goes back to the UVM base that says what it
   is and adds an `implements` clause. The four empty overrides have nowhere to live and are gone.
3. **Split the registry by role.** `tb_registry` holds `r_q`, `d_q` and `c_q`, and each component
   registers itself in its own `build_phase` after the null check on the injected registry.

## Count

Six classes become three interface classes and five classes. Nine overrides become five, all of
which do work. One base-typed queue becomes three role-typed queues.

## Tool notes

Both files parse under Verible and lint clean under Verilator 5.052 with no warnings. Verilator
enforces one of the two compile-time rules this example relies on: adding `clockable` to
`pkt_scoreboard` without a `tick()` is rejected, citing IEEE 1800-2023 8.26, while pushing a
`pkt_monitor` handle into the `clockable` queue is accepted. The second rule is the standard's, not
this toolchain's.
