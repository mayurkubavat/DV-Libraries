# Explicit Dependency Wiring

Entry: `catalog/cfg-explicit-wiring.md`. Smell removed: `catalog/cfg-service-locator.md`.

`before.sv` builds a link environment of `cfg.lanes` agents, each holding a driver. The test
publishes one `link_cfg` on the wildcard scope `"*"`, and every level fetches it again: the
environment, each agent, and each driver. Three classes name the database, so the handle is pulled
once per component in the subtree. Nothing in any declaration says which components depend on
`link_cfg`; only the `build_phase` bodies do, and only by string.

## Refactoring steps

1. **Remove the leaf lookups.** Delete the `uvm_config_db::get` calls from `lane_driver` and
   `lane_agent` and leave `link_cfg cfg;` as a plain member. The driver keeps a `build_phase`, but
   its only job is now the guard in step 2, not a database lookup.
2. **Make each parent assign its children's members after `create`.** The environment sets
   `lanes[i].cfg` in the same `foreach` that constructs the agent, and the agent sets `drv.cfg`
   on the line after it creates the driver. Both the agent and the driver open their `build_phase`
   by testing `cfg == null` and calling `uvm_fatal`, so a forgotten assignment names the child that
   was missed instead of a null dereference later in the run.
3. **Keep one exact-scope `set` and `get` at the test-to-env boundary.** The test publishes at
   scope `"env"` rather than `"*"`, and the environment performs the single remaining `get`.

## Count

With the default of four lanes, nine `get` calls become one. In general the environment, the
N agents and the N drivers make 2N+1 lookups before the refactoring and one after, and the
wildcard `set` becomes an exact-scope `set`.

## Tool notes

Both files parse under Verible and lint clean under Verilator, logged in `build/verilator.log`.
