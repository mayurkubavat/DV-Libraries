# Shallow Test Hierarchy

Entry: `catalog/fnd-shallow-hierarchy.md`. Smell removed: `catalog/fnd-deep-test-hierarchy.md`.

`before.sv` is a memory-controller test stack built by subclassing. `base_test` builds the
environment, `mc_test` sets the memory size, `mc_ecc_test` turns ECC on, `mc_ecc_stress_test`
lengthens the run and `mc_ecc_stress_seed7_test` fixes a seed knob, with `mc_perf_test` hanging off
`mc_test` as a sibling. Five `extends` links separate `uvm_test` from the deepest test, and the
five classes below `base_test` each have a `build_phase` whose whole body is `super.build_phase`
plus one assignment. The memory size chosen in `mc_test` reaches the four classes that descend from
it, none of which mentions memory size.

## Refactoring steps

1. **List every field the chain sets.** `mem_kb`, `ecc_en`, `stress_len` and `seed_knob`.
2. **Make them a config object.** `mc_test_cfg` holds the four fields with their defaults.
3. **Collapse the chain to two levels.** `base_test` builds the environment; `mc_test` is the one
   concrete test. It reads a variant string, fatal if the key is unset, fills `mc_test_cfg` from a
   `case` table whose `default` arm is fatal too, then hands the object to the environment through
   `uvm_config_db`.
4. **Move behaviour into sequences.** `mc_stress_seq` extends `mc_seq` and replaces it by factory
   override, named in the `mc_ecc_stress` arm, so behaviour that no knob expresses costs no class.

## Count

Six test classes on five levels become two test classes on two levels. The five runnable variants
of `before.sv` become the five rows of one `case` statement.

## Tool notes

Both files parse under Verible and lint clean under Verilator 5.052 on the first run, the string
`case` included. The stub has no factory override API and its `get_type()` returns null, so
`after.sv` names `set_type_override_by_type(mc_seq::get_type(), mc_stress_seq::get_type())` in a
comment and demonstrates the variant mechanism through the config-object table, which is the
executable half.
