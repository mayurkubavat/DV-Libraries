---
id: seq-stimulus-builder
kind: pattern
name: Stimulus Builder
chapter: 8
layer: sequences
se_principles: [test-data-builder, builder, evident-data]
fixes: [seq-object-mother]
fixed_by: []
evidence: moderate
se_origin: [freeman2009goos, meszaros2007xunit, beck2002tdd, bavota2015testsmells]
dv_known_uses: [edelman2020guidelines, edelman2022polymorphism]
example: examples/seq-stimulus-builder
---
## Intent

Build stimulus with a small chainable builder that fixes only the fields a test depends on and
leaves every other field to the solver.

## Problem and forces

A test needs a 64-byte packet carrying a VLAN tag with a broken CRC, because that is the case it
was written for. Every other field is irrelevant to it and better left varying. So the engineer
writes a helper returning that packet, the next writes one for a jumbo frame, and nothing pushes
back until the fourth or fifth function, by which time adding to the class is the smallest edit
available. The helper was never the problem. The library it grew into is, and three
forces hold it there.

**Combinations multiply while attributes are added one at a time.** Three sizes, a VLAN flag and a
CRC flag take twelve functions to cover exhaustively. A priority field added later does not add
one function. It crosses the other three and doubles the set.

**The data the test depends on is not at the test.** Meszaros catalogs the reader's side of that
as Obscure Test, and the helper itself, without prejudice, as Test Utility Method
[@meszaros2007xunit]. The original catalog's nearer name is Mystery Guest
[@vandeursen2001testsmells], but the research note records it by name alone, so reading it as
covering a helper class beside the test is this entry's own. The helper is not wrong;
the helper that hides what the test depends on is. Test smells generally carry a measured cost:
comprehension about 30 percent better on smell-free tests in a controlled experiment
[@bavota2015testsmells].

**Every field the helper assigns stops being random.** It decides fields its caller never
mentioned, so the item's own constraints are never solved and a library of pre-built items
quietly turns constrained-random stimulus off.

Edelman and Spear point at the fix without naming it. They recommend giving sequences user-defined
virtual methods with arguments rather than fields alone, and checking `randomize()` return values
[@edelman2020guidelines]. Reading the first as covering item construction as well as sequence
control is this entry's extension, not the paper's claim.

## Structure

Three roles.

The **item** is an ordinary `uvm_sequence_item` with its own `rand` fields and constraints. It
knows nothing about the builder, and nothing here moves a constraint out of it.

The **builder** is one class. It holds a recorded-intent pair per settable field, a `has_` bit and
a `want_` value; a static entry point returning a fresh builder; one setter per field; and
`build()`. Each setter records its pair and returns `this`.

The **call site** is the sequence. It chains the setters for the fields it depends on, calls
`build()`, and names no other field.

```systemverilog
class pkt_builder extends uvm_object;
  `uvm_object_utils(pkt_builder)
  local bit has_size = 0; local int want_size = 64;
  function new(string name = "pkt_builder"); super.new(name); endfunction
  static function pkt_builder start(); return pkt_builder::type_id::create("b"); endfunction
  function pkt_builder size(int n); has_size = 1; want_size = n; return this; endfunction
  function pkt_item build();
    int ok; pkt_item it = pkt_item::type_id::create("it");
    ok = it.randomize() with { if (has_size) size == want_size; };
    if (ok == 0) `uvm_fatal("BLD", "pkt_item randomize failed")
    return it;
  endfunction
endclass
```

Two SystemVerilog mechanisms carry the shape. A setter returns `this`, so its return type is the
class itself, which is legal and is what lets the next call be written on the result of the last.
And `build()` assembles the recorded intents into one inline constraint block, a guarded constraint
per pair, rather than assigning fields. A guard whose `has_` bit is 0 contributes nothing, so an
unstated field is left to the item's own constraints. Identifiers inside a `with` block resolve
first in the scope of the object being randomized and then in the caller's, which is why `size`
there is the item's field and `want_size` the builder's.

## Worked example

`examples/seq-stimulus-builder` holds the pair. In `before.sv` a `pkt_factory` class carries twelve
static `make_*` functions, the product of three sizes, VLAN on or off and CRC good or bad. Each
creates a `pkt_item` and assigns all four of its fields, including `prio`, which no function name
mentions and every function pins to 0. `pkt_seq.body` calls `make_small_bad_crc_vlan` and
`make_jumbo`, and neither call says what its packet contains. A comment marks the thirteenth
function: a test wanting high priority adds one, and priority crosses the other three attributes,
taking twelve to twenty-four.

`after.sv` applies the five steps in the directory's `README.md`. `pkt_factory` varied three
attributes, so `pkt_builder` gets three setters, `size`, `vlan` and `bad_crc`, and three
`has_`/`want_` pairs. `build()` writes one `randomize() with` block holding three guarded
constraints, assigns the result to an `int` and fails with `uvm_fatal` when it is 0. The first
call site reads `pkt_builder::start().size(64).vlan(1).bad_crc().build()` and names the three
fields the test depends on. The second names one, `size(9000)`, leaving its VLAN and CRC to the
solver. `prio` has no setter, so the field `pkt_factory` pinned twelve times is random here.

Both sides hold 4 classes, `before.sv` in 61 lines and `after.sv` in 56.

## Consequences

The test states its own data. Beck's pattern language for test code names that property Evident
Data [@beck2002tdd]; the research note records the name without a definition, so reading a chained
call site as an instance is this entry's own. What a reader can check is narrower: the
first call site names three of the packet's four fields, and omits the one the test does not
depend on.

Growth becomes linear. A new settable field is one pair, one setter and one guard, whatever the
other fields do, because the guards do not interact.

Unstated fields stay random, so a builder call is still constrained-random stimulus and its
coverage reflects what the solver chose.

The costs are three. Chainable setters are verbose: each is a function declaration with a return
type, two assignments and a `return this`, so the example's builder spends three lines where three
arguments to one function spend one. The builder duplicates part of the item's shape, a pair per
settable field, so a field added to the item is invisible until someone adds a setter. And
`build()` is a second place randomization can fail; its `uvm_fatal` names the builder, not the
test, so the message must carry enough to find the call site.

## When not to use it

An item with two fields. If all a test states is `addr` and `len`, then
`it.randomize() with { addr == 32'h100; len == 4; }` at the call site is shorter than a builder
class and leaves everything else equally random.

A handful of golden transactions that must be bit-exact and shared. A packet whose bytes come from
a specification example is not stimulus a test configures. It is a constant, and a named constant
object built once and cloned is the honest shape; a builder implies a freedom it lacks.

Constraint text worth reusing rather than field values worth stating. When what varies between
tests is a body of rules, address alignment or burst-length ranges, wanted by several tests in
different combinations, reuse the constraint, not the value. That is `fnd-constraint-policy`,
Constraint Policy Object, which attaches constraint variants to an item as objects. The two divide
on what the test supplies: a builder takes values a test names, a policy takes rules a test
selects. A builder whose setters are growing bodies of constraint text has crossed that line.

## Smell it prevents

`seq-object-mother`, Object Mother Fixture: a class of static functions returning pre-built
transactions, one per combination, with names that concatenate attributes and call sites whose
data cannot be read without opening the class. Replacing them with recorded intents removes the
reason to add the thirteenth: the builder grows with the fields, not with their product.

## Known uses

Neither DV source publishes this builder. Edelman and Spear come closest: their guideline paper
recommends that sequences carry user-defined virtual methods with arguments rather than field
assignment alone, and that `randomize()` return values be checked, both of which this pattern does
[@edelman2020guidelines]. Edelman's later polymorphism paper shows transactions and sequences added
to an existing testbench through factory overrides and virtual methods without changing existing
code [@edelman2022polymorphism]. Extension without modification is the property a builder's
one-setter-per-field growth shares, but that paper reaches it by override rather than
construction, so the connection is this book's.

The DV form itself comes from the research notes, whose test-smell section proposes a Test Data
Builder written as a constrained `uvm_sequence_item` with `randomize() with` as the DV-native
replacement for an Object Mother. That proposal is the note's own, a mapping rather than reported
practice, and this entry is its first worked form.

## SE origin and evidence

The origin is the Test Data Builder, for which the research notes record Freeman and Pryce's book
as the source [@freeman2009goos]. The notes register it by name only, so the structure above, the
recorded-intent pairs and the guarded inline block, is this book's construction of it in
SystemVerilog rather than a transcription. The supporting vocabulary is from the same literature:
Test Utility Method and Obscure Test from Meszaros [@meszaros2007xunit], Evident Data from Beck
[@beck2002tdd].

Evidence tier: **moderate**, and the two halves of the grade come from different places. The
reason to act is strong: test smells impairing comprehension and correlating with defects is item 3
of the ranked list in the research notes, held up by a controlled experiment and a large mining
study, with a standing caveat about detector validity rather than the effect
[@bavota2015testsmells]. The smell this pattern fixes is graded on that item.

What is not strong is this shape. No study in these notes measures a builder in test code, in any
language, against an alternative. It is the standard remedy the SE test-pattern literature offers
and what the research note proposes for DV, but the case rests on two things a reader can check in
the example: the combinatorial growth is real and the builder does not have it, and the data a test
depends on moves back to the test. That is enough for a recommendation and not for a rule.
