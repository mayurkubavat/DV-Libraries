# Constraint Policy Object

Entry: `catalog/fnd-constraint-policy.md`. Smell removed: `catalog/fnd-mixin-chain.md`.

`before.sv` varies a bus transaction's constraints by mixin. `aligned_mixin`, `short_burst_mixin`
and `no_err_mixin` are parameterized classes whose one parameter is the class they extend, each
adding one constraint block. The test wants all three, so its item type is the nesting
`no_err_mixin#(short_burst_mixin#(aligned_mixin#(bus_item)))`, and an override elsewhere either
spells that out again or names `bus_test::item_t`.

The chain also loses a constraint. `short_burst_mixin` names its block `c_len`, and so does
`bus_item`. A derived block of the same name replaces the base block rather than adding to it, so
the `[1:64]` bound is gone in the mixed type and nothing reports the loss.

## Refactoring steps

1. **One policy class per mixin.** `aligned_policy`, `short_burst_policy` and `no_err_policy` each
   extend the marker base `bus_policy` and own the `rand` field their constraint talks about.
2. **Give the item a handle per policy kind.** `bus_item` declares `rand aligned_policy p_al` and
   the other two. A `rand` object handle is randomized with its container, so an attached policy
   adds its constraints to the next `randomize()`.
3. **Tie each governed field to its policy.** The item declares
   `constraint c_tie_al { if (p_al != null) addr == p_al.a; }`, and likewise for `len` and `err`.
   A detached policy is null and ties nothing.
4. **Attach instead of naming types.** The test creates `bus_item` and assigns policies.

## Count

Four item-side classes in `before.sv` become five in `after.sv`: one item, one marker base and
three policies. Seven nested types become one item type. The test attaches two policies of three,
leaving `err` free.

## Tool notes

Both files parse under Verible and lint clean under Verilator 5.052, mixin chain and tie
constraints included. Verilator rejects `if (!it.randomize())` with `WIDTHTRUNC`, modelling
`randomize()` as 32 bits wide, so both files write `if (it.randomize() == 0)`.
