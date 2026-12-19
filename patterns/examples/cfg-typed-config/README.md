# Typed Validated Configuration

Entry: `catalog/cfg-typed-config.md`. Smell removed: `catalog/cfg-mutable-after-build.md`.

`before.sv` uses one `vip_common_cfg` for two jobs at once. The environment sets `lanes` to 3,
which the protocol does not allow, and nothing says so until the illegal width shows up in
waveforms. The physical layer agent writes `flit_mode` and `cxl_mode` into the same object at time
100. The virtual sequence also waits `#100`, so it reads `flit_mode` in the time step the agent
writes it, with nothing ordering the two. Which value it sees depends on scheduling, and nothing
records that the read and the write are related.

## Refactoring steps

1. **Add `validate()` and call it once at end of elaboration.** The invariants that were comments
   become code in one method, which collects every violation into a string and issues one
   `uvm_fatal`. A run with two illegal fields names both rather than one per iteration.
   `link_env::end_of_elaboration_phase` is the only call site.
2. **Split the negotiated fields into `link_state`.** `flit_mode` stays in the config as the
   requested mode; `flit_active` and `cxl_active` move to a `link_state` whose only writer is
   `phy_agent`. `validate()` sets `m_frozen`, and `phy_agent` asserts `is_frozen()` before
   writing, so a deleted call site is caught. `phy_agent` also null-checks both
   injected handles in its `build_phase`.
3. **Make readers wait on state instead of polling config.** `link_vseq` holds a `link_state` and
   no config handle. Its `wait (st.cxl_active)` replaces the bare `#100` and states the ordering
   the before version left to the scheduler.

## Tool notes

Both files parse under Verible. This is the catalog's first example pair with delays in it, so
`scripts/check_examples.sh` passes `--timing` to Verilator. Both files lint clean, logged in
`build/verilator.log`.
