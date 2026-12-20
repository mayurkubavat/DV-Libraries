# UVM Stub Package

This stub package exists only so catalog examples can parse and lint without a simulator. It is not a UVM implementation. API names follow UVM 1.2 / IEEE 1800.2.

## API surface

Classes: `uvm_object`, `uvm_component` (with the standard phase methods), `uvm_env`, `uvm_agent`,
`uvm_driver#(REQ)`, `uvm_monitor`, `uvm_sequencer#(REQ)`, `uvm_sequence_item`,
`uvm_sequence#(REQ)`, `uvm_test`, `uvm_phase`, `uvm_config_db#(T)`, and the object and component
registries behind the `*_utils` macros.

Enumerations: `uvm_active_passive_enum`, whose members are `UVM_PASSIVE` and `UVM_ACTIVE`, and
`uvm_verbosity`, whose members are `UVM_NONE`, `UVM_LOW`, `UVM_MEDIUM` and `UVM_HIGH`. `uvm_agent`
carries an `is_active` field of the first type, defaulting to `UVM_ACTIVE`.

Macros in `uvm_macros.svh`: `uvm_object_utils`, `uvm_component_utils` and their `_param_` variants,
and the message macros `uvm_info(ID, MSG, V)`, `uvm_warning(ID, MSG)`, `uvm_error(ID, MSG)` and
`uvm_fatal(ID, MSG)`. Each message macro expands to a `$display` that already ends in a semicolon,
so examples write the call without a trailing one.

TLM analysis pair:

- `uvm_port_base`: empty common base so a port can take an imp as an argument.
- `uvm_analysis_port#(T)`: `new(name, parent)`, `write(t)`, and `connect(uvm_port_base provider)`.
  `connect` is a no-op added for `examples/agt-passive-monitor/after.sv`, which needs the call to
  compile; earlier examples name their `connect` in a comment instead.
- `uvm_analysis_imp#(T, IMP)`: `new(name, imp)`.

There is no factory override API, no callback facility and no phase scheduler, and
`uvm_config_db#(T)` keys a `set` by `{inst_name, ".", field_name}` and a `get` the same way, so a
`set` scoped to a child instance is not found by that child's own `get` with an empty `inst_name`.
Examples that want any of this say so in their own `README.md`.

## What this stub does not enforce

- `uvm_analysis_imp#(T, IMP)`'s `IMP` parameter is unconstrained beyond its default of
  `uvm_component`, so an imp whose `IMP` names a non-component, such as a `uvm_sequence` subclass,
  parses and lints clean under this stub. Real UVM builds an imp as a port on a component and would
  reject it.
- Interface-class role membership in a role-typed queue is not enforced. Verilator rejects a class
  that names an interface class role without defining its method, but it accepts pushing a handle
  that does not implement the role into a queue typed on that role.
- Constraints are parsed, not solved. Verilator does not evaluate `constraint` blocks or check
  constraint-override semantics; a claim about what a constraint does or overrides is stated from
  the language standard, not demonstrated by the toolchain.
- `uvm_config_db#(T)` keys a `set` by `{inst_name, ".", field_name}` and discards `cntxt`, so a
  `set` scoped to a path and a `get` on the same field with an empty `inst_name`, the idiomatic
  parent-sets-a-scope, child-gets-with-`""` pair, does not round-trip.

`LINT_OK` means an example parses and lints clean against this stub. It is not evidence that the
example is correct UVM.

## Known Verilator limits

Verilator flags `import uvm_pkg::*;` as potentially polluting the global namespace:
```
%Warning-IMPORTSTAR: examples/_smoke/before.sv:2:15: Import::* in $unit scope may pollute global namespace
    2 | import uvm_pkg::*;
      |               ^~
```

This is expected behavior for wildcard imports in Verilator and does not weaken the stub, and it
is raised against each example's own import line rather than anything here, so
`scripts/check_examples.sh` passes `-Wno-IMPORTSTAR`.
