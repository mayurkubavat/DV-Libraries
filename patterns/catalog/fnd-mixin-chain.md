---
id: fnd-mixin-chain
kind: smell
name: Mixin Chain
chapter: 5
layer: foundations
se_principles: [deep-inheritance, speculative-generality]
fixes: []
fixed_by: [fnd-constraint-policy]
evidence: moderate
se_origin: [daly1996depth, prechelt2003depth, fowler2018refactoring]
dv_known_uses: [timi2020composition, timi2014mixins]
---
## Symptom

The declaration is the first signal: a class parameterized on the class it extends, written
`class m #(type BASE = item) extends BASE`. One of those is an idiom. Several of them, stacked, are
this smell.

Three more signs travel with it. A type name in a test is three parameterizations deep, so the
combination the test wants is spelled rather than chosen. A factory override has to restate that
whole nesting, or reach through the test class for its typedef, because the only short name the
type has is scoped inside that class. And two classes in one chain constrain the same field, which
in IEEE 1800-2017 means the derived constraint block replaces the base block of the same name
rather than intersecting with it, so one of the two rules is silently not in force.

## Why it happens in DV

Constraint text is worth reusing and SystemVerilog gives few ways to reuse it. Before policy objects
the choices were to copy the block into each item, to generate it with preprocessor macros, or to
put it in a class and inherit. Timi's 2014 post documents the third as the DV idiom, mixins as
parameterized classes taking the base as a type parameter, and warns against the preprocessor
alternative [@timi2014mixins]. It is good advice, and the first mixin proves it: one block, applied
to any base, no copies.

The second is still elegant. The cost arrives at the third, when the combinations outnumber the
mixins and the type names start carrying the combination. Nothing in the chain fails on the day it
is written, and UVM's own teaching is that a variant is a subclass, so each new mixin looks like the
same good decision as the first.

## Cost

Timi names three failures against the idiom: name collisions between blocks, chains that are
hard to read, and type explosion as combinations multiply [@timi2020composition]. The collision is
the expensive one, because the language resolves it silently and the lost constraint shows up as
stimulus nobody asked for rather than as an error.

The depth has a measured cost of its own. Two controlled experiments on inheritance depth agree that
maintenance time rises past two or three levels, and disagree only about whether shallow hierarchies
help [@daly1996depth; @prechelt2003depth]. A three-mixin chain is at that depth before the item's
own base classes are counted.

The last cost is the mixins nobody uses. Variants written because they might combine, for
combinations no test asks for, are Speculative Generality in Fowler's catalog: structure paid for
against a future that has not arrived [@fowler2018refactoring].

## Worked example

`examples/fnd-constraint-policy/before.sv` is the smell in under fifty lines. Three mixins over a
bus transaction give the test the type
`no_err_mixin#(short_burst_mixin#(aligned_mixin#(bus_item)))`, one of the seven non-empty
combinations the three could produce. `short_burst_mixin` names its constraint block `c_len` and so
does `bus_item`, so the item's `[1:64]` length bound is replaced rather than narrowed, and no tool
in the flow reports it. `after.sv` is the fixed form and the directory's `README.md` narrates the
steps.

## Refactoring

Apply `fnd-constraint-policy`, Constraint Policy Object. List the mixins in the chain; each becomes
one policy class extending a shared abstract base and owning the `rand` fields its constraint talks
about. Give the item one `rand` handle per policy kind, and one tie constraint per governed field,
each guarded on its handle being non-null so that a detached policy contributes nothing. Then change
the tests: they create the one item type and assign the policies they want, instead of naming a
type. Four item-side classes in the worked example become five, and seven possible types become one.

## Detection hint

Two greps find most of it. The declaration form `#(type` followed by `extends` and the same
identifier is the idiom itself, worth listing rather than flagging. A type name containing two or
more nested `#(` is the chain, and that one is worth flagging wherever it appears in a test or a
factory call. The third signal needs a parser rather than a grep: two constraint blocks of the same
name in one inheritance chain, which is the collision, and the same field constrained by two blocks
in that chain, which is the collision waiting to happen.
