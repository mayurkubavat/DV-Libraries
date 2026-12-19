# Documented Extension Point

Entry: `catalog/agt-extension-point.md`. Smell removed: `catalog/agt-callback-sprawl.md`. It is
also the second fixer of `catalog/agt-whole-driver-override.md`.

`before.sv` is an AXI-like write driver whose extension surface is a callback queue. `axi_cb`
declares seven hooks. `run_phase` calls three, and only `on_beat` and `on_resp` have an overrider:
`pre_addr` is called and overridden by nothing, and the last four are called by nothing and
overridden by nothing. Two concrete callbacks are pushed into the queue from two places,
`axi_env.build_phase` and `axi_test.end_of_elaboration_phase`, and their `on_beat` methods
disagree: one reads `it.data` and the other overwrites it, so what the reader saw is settled by
which phase each registration sits in.

## Refactoring steps

1. **Keep only the hooks something overrides.** `on_beat` and `on_resp` survive as `virtual`
   methods on `axi_driver` itself. `pre_addr` and the four dead hooks go.
2. **Write the contract down.** A comment table above the class gives each hook, when it is
   called and what it may change, and each method repeats its row above its declaration.
3. **Delete the registry.** `axi_cb`, the `cbs` queue, all three `foreach` loops and both
   registration sites are gone.
4. **Extend by subclassing.** `axi_driver_err_inject extends axi_driver` replaces `axi_err_cb`,
   adding nothing but the overridden `on_beat`.

The logging callback has no counterpart on the after side: one instance cannot have two
subclasses, so a second customization composes a policy object instead, as
`examples/fnd-compose-over-inherit` does.

## Count

Hook methods go from 7 to 2, registration sites from 2 to 0, classes from 7 to 4, and the file
from 78 lines to 56.

## Tool notes

Both sides parsed under Verible and linted clean under Verilator 5.052. The stub has no
`uvm_callbacks`, so `before.sv` writes its own callback base and queue, and no factory override
API, so `after.sv` names `set_type_override_by_type` in a comment and builds the variant directly.
