# Stimulus Builder

Entry: `catalog/seq-stimulus-builder.md`. Smell removed: `catalog/seq-object-mother.md`.

A router testbench builds packet stimulus. In `before.sv` a class of static `make_*` functions
returns ready-made packets, one function per combination of three sizes, vlan on or off and CRC
good or bad. The three SMELL comments mark the mother, its growth and the call site.

## Refactoring steps

1. **List the attributes the mother functions vary.** Three: size, vlan and CRC. The twelve
   functions are their product, and each one also pins `prio`, which no caller asked about.
2. **Give each attribute one setter.** `size(int n)`, `vlan(bit v)` and `bad_crc()` each record an
   intent in a `has_`/`want_` pair and return `this`, so call sites chain.
3. **Let `build()` randomize the rest.** It writes one `randomize() with` block holding one
   guarded constraint per recorded intent, and checks the return value.
4. **Replace the call sites.** Each now names the fields its packet depends on and no others.
5. **Delete the mother.** Nothing calls it.

## Count

`before.sv` holds 4 classes in 61 lines, `after.sv` 4 in 56. Twelve mother functions become three
setters, `start()` and `build()`.

## Tool notes

Both sides parse under Verible and lint clean under Verilator 5.052, with no stub change and no
suppression. Verilator accepts chaining a method call onto a static function's return value,
`pkt_builder::start().size(64)`, and accepts `if (has_size) size == want_size;` inside an inline
constraint block. Inside that block `size` resolves to the item's field and `want_size` to the
builder's, which is IEEE 1800-2017 inline constraint scoping and not something these tools
demonstrate. `randomize()` is assigned to an `int` and compared with `== 0`, because Verilator
rejects `!it.randomize()`. The stub has no `start` and no sequencer pull port, so both sequences
push into a local queue and the test calls `body()` directly.
