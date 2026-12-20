---
id: seq-object-mother
kind: smell
name: Object Mother Fixture
chapter: 8
layer: sequences
se_principles: [general-fixture, mystery-guest, object-mother]
fixes: []
fixed_by: [seq-stimulus-builder]
evidence: strong
se_origin: [fowler2006objectmother, vandeursen2001testsmells, bavota2015testsmells,
  spadini2018testsmells]
dv_known_uses: [edelman2020guidelines]
---
## Symptom

A class whose public surface is static `make_*` functions returning pre-built transactions of one
type. Three more signs travel with it.

Names that concatenate attributes. `make_small_bad_crc_vlan` names three in one identifier, and the
set is a product rather than a list: three sizes crossed with a VLAN flag and a CRC flag
is twelve functions.

A sequence whose stimulus cannot be read where it is written. The call says `make_jumbo` and the
reader opens another file to find out what that means.

Every field assigned. A function returning a fully built item decides fields its caller never
mentioned, so those fields are the same in every test and the item's constraints are never solved.

## Why it happens in DV

Sequences need items, and a helper returning a ready item is the first refactoring anyone does, and
the right one the first time. The smell is not the helper but the twelfth, and no step in
between is where a reviewer objects.

Each new test adds one function, so the cost is never paid at once. The function is two lines
next to eleven like it, and writing it is faster than reading the eleven to see whether one fits.

UVM offers nothing between `type_id::create` plus field assignment and a `randomize() with` block
written at every call site. Edelman and Spear recommend that sequences be given user-defined
virtual methods with arguments rather than field assignment alone [@edelman2020guidelines]. The
note records that recommendation for sequences; reading it as covering item construction too, and
this smell as what fills the gap, is this book's extension, not the paper's claim.

## Cost

The shape has a name in the SE literature. Fowler's bliki entry records Object Mother and credits
a Thoughtworks project and a 2001 XP Universe paper [@fowler2006objectmother].
That it grows into a god fixture is the research note's own judgement, written into its pitfall
list against that entry and against Freeman and Pryce rather than quoted from either.

The test-smell catalog supplies General Fixture, the one setup serving tests with different needs
[@vandeursen2001testsmells]. Its Mystery Guest names the unreadable call site more nearly, but the
research note records it by name alone, so applying it to a helper class beside the test is this
entry's own.

The measured cost is comprehension and defects. Bavota and colleagues found a smell in 86 percent
of the JUnit classes they surveyed and comprehension about 30 percent better on smell-free tests in
a controlled experiment [@bavota2015testsmells]. Spadini and colleagues found smelly tests
more change- and defect-prone, and the production code they exercise more defect-prone
[@spadini2018testsmells]; the smells they single out are Indirect Testing and Eager Test, so that
result reaches this one as a family member, not by name.

The DV-specific cost is the one no SE study measures. Stimulus meant to be constrained-random is
not random at all, and the coverage it credits is that of twelve fixed points.

## Worked example

`examples/seq-stimulus-builder/before.sv` is the smell in 61 lines. `pkt_factory` carries twelve
static functions, three sizes crossed with VLAN on or off and CRC good or bad, each assigning all
four fields of a `pkt_item` including the `prio` no function name mentions. `pkt_seq.body` calls
two of them and says nothing about either packet. A comment marks the thirteenth function, which a
test wanting high priority adds and which takes twelve to twenty-four. `after.sv` is the fixed
form and the `README.md` has the steps.

## Refactoring

Apply `seq-stimulus-builder`, Stimulus Builder, in five steps. List the attributes the functions
vary, three in the example for twelve functions. Give each one a setter that records the
intent and returns `this`. Write one `build()` that turns the recorded intents into a single
`randomize() with` block of guarded constraints and checks the return value. Replace each call
site with a chain naming only the fields that test depends on. Delete the mother, which by then
has no callers.

## Detection hint

Two checks, neither exact. Flag a class holding more than a project threshold of static functions
returning the same `uvm_sequence_item` subclass; the threshold is the judgement and four is worth a
look. Flag identifiers matching `make_` or `create_` followed by two or more attribute
words joined by underscores, which needs no type model and no threshold but does need a
per-project word list to avoid ordinary names.

Neither sees the harm directly. A mother with three functions and unreadable call sites passes
both, and a legitimate set of shared constants fails the first.
