---
id: fnd-constraint-policy
kind: pattern
name: Constraint Policy Object
chapter: 5
layer: foundations
se_principles: [strategy, composition-over-inheritance]
fixes: [fnd-mixin-chain]
fixed_by: []
evidence: contested
se_origin: [gamma1994, zhang2012patterns, vokac2004patterns]
dv_known_uses: [timi2020composition, timi2014mixins, morris2021constraints]
example: examples/fnd-constraint-policy
---
## Intent

Attach a transaction's constraint variants to it as objects, so that a test combines the ones it
wants at run time rather than naming a type built by stacking one parameterized subclass per
variant.

## Problem and forces

Constraints vary by test. One wants aligned addresses, another short bursts, a third both and no
error injection. The constraint text is worth reusing: a rule retyped into four tests is four places
to fix when the protocol changes.

DV practice has a mechanism for that reuse. Timi's mixin idiom writes each reusable piece as a
parameterized class whose one parameter is the class it extends, so a mixin applies to any base; the
post also warns against preprocessor macros for the same job [@timi2014mixins]. Applied to
constraints, each mixin adds one constraint block, and stacking them lets a test name the nesting it
wants. Four forces turn the idiom into a maintenance problem, three of them reported by the
practitioner source that proposes the replacement [@timi2020composition].

**Every combination is a type.** Three mixins cover seven non-empty combinations, and each one a
test asks for is another type to spell somewhere. A fourth variant takes that to fifteen. The count
grows with the variants rather than with the combinations anyone uses, which is what makes it a type
explosion [@timi2020composition].

**Names collide silently.** Two classes in one chain may name a constraint block alike. In IEEE
1800-2017 a derived block replaces the base block of the same name instead of intersecting with
it, so the base rule is gone from the mixed type and no tool reports the loss. Name collisions are
one of three failures Timi records against the idiom [@timi2020composition].

**The chain is the type name.** Unreadable chains are another of Timi's three
[@timi2020composition]. A chain three deep is three nested parameterizations, and that name appears
wherever the type does, including in any factory override that substitutes it, which is this book's
reading rather than his claim.

**Depth costs on its own.** A three-mixin chain puts three levels of inheritance above the item, at
the edge of the range where the two controlled experiments on inheritance depth agree that
maintenance cost rises [@daly1996depth; @prechelt2003depth].

## Structure

Three roles. The **policy base** is an abstract class the concrete policies extend. It declares no
operation, because the item reads a policy's random fields through a typed handle rather than
calling it. It carries no factory registration, since `uvm_object_utils` generates a `create` that
constructs the registered type and an abstract class cannot be constructed. The **concrete
policies** are one class per variant, each declaring the `rand` fields its constraint talks about
and one block over them. The **item** holds one `rand` handle per policy kind and one tie constraint
per field a policy may govern.

```systemverilog
class aligned_policy extends bus_policy;
  `uvm_object_utils(aligned_policy)
  rand bit [31:0] a;
  constraint c_al { a[1:0] == 2'b00; }
endclass
class bus_item extends uvm_sequence_item;
  rand bit [31:0] addr;
  rand aligned_policy p_al;
  constraint c_tie_al { if (p_al != null) addr == p_al.a; }
endclass
```

The mechanism is IEEE 1800-2017's. A `rand` object handle is solved together with its container, so
attaching a policy before `randomize()` adds that policy's random variables and constraints to the
item's solve, and a null handle contributes neither. The tie constraint turns the policy's own field
into a rule about the item's field, and the null guard is what makes an unattached policy free.
Reading this solver rule as the machinery under Timi's composed policies is this book's inference:
the post is recorded as proposing policy objects composed into instances, not as explaining how the
solver treats them [@timi2020composition].

## Worked example

`examples/fnd-constraint-policy` holds the pair. In `before.sv` a bus transaction's constraints vary
by mixin. `aligned_mixin`, `short_burst_mixin` and `no_err_mixin` each take the class they extend as
their one parameter and add one constraint block. The test wants all three, so its item type is
`no_err_mixin#(short_burst_mixin#(aligned_mixin#(bus_item)))`, and an override written outside
`bus_test` either spells that nesting out again or reaches in for `bus_test::item_t`.

The file also shows the collision. `short_burst_mixin` names its block `c_len`, and so does
`bus_item`. The derived block replaces the base block, so the item's `[1:64]` length bound is not
intersected with the mixin's `[1:8]`; it is absent from the mixed type.

`after.sv` applies four steps, narrated in the directory's `README.md`. Write one policy class per
mixin, each extending the marker base `bus_policy` and owning the `rand` field its constraint talks
about. Give `bus_item` one `rand` handle per policy kind. Add one tie constraint per governed field,
guarded on its handle being non-null. Have the test create `bus_item` and assign the policies it
wants. Four item-side classes become five, one item plus a base plus three policies, and the seven
types the three mixins could combine into become one. The test in `after.sv` attaches two of the
three policies and leaves the third null, which leaves `err` free.

## Consequences

A combination stops being a type. It is a line of assignment per variant, chosen while the test
runs, and a variant the team never uses costs nothing beyond its own policy class. The factory sees
one item type however a test was configured, so a type override applies to every combination at
once, not to one spelling of one chain. Each policy is also a small object a test can build and
randomize on its own, which a mixin buried in a type name is not.

The costs are real and mostly fall on the item. A tie constraint has to exist for every field a
policy may govern, so the item's author decides in advance which fields are open to policies;
`after.sv` carries three tie constraints for three fields. A policy that is never attached
contributes nothing and reports nothing, so a test that forgets an assignment still randomizes,
still passes and still credits coverage to stimulus it did not constrain. A `post_randomize` check
that fails when a required handle is null converts that silence into an error, in the item that
requires the policy rather than in every test. The policy's fields also mirror the item's in type
and width, so a field that widens has two declarations to change. The abstract base, in this shape,
is a family name rather than a polymorphic interface, since the item names each concrete policy
type.

## When not to use it

Two or three fixed constraint sets that never combine do not need it. If each test wants exactly one
of them, `randomize() with` at the call site or one subclass per set is shorter than a base, a
policy class, a handle and a tie constraint, and the pattern's flexibility is Speculative Generality
bought at a base plus a class per set [@fowler2018refactoring].

Constraints that the solver must see as one block are a second exclusion. Splitting a rule across an
item and a policy leaves the solver more variables and an object per attached policy, and a
constraint set already at the edge of its budget is not the place to add them.

The third case is a team whose customization mechanism is the factory override of item subclasses.
This pattern deliberately makes one item type, which is what the factory then sees, so overrides
that used to select a variant have nothing left to select. Adopting it moves that selection into
whatever builds the item, and a team that cannot move it should not start here.

## Smell it prevents

`fnd-mixin-chain`, Mixin Chain: parameterized classes whose parameter is the base class, stacked
until a combination has a type name, with a collision wherever two blocks in the chain share a name.
Turning each mixin into a policy object leaves one item type and moves the combination into data.

## Known uses

Timi's 2020 post is the DV source for this design. It argues that mixin-based constraint layering
suffers name collisions, unreadable chains and type explosion, and proposes constraint policy
objects composed into the instance instead. It does not cite the Gang of Four, so the attribution to
Strategy below is this book's reading, not the author's [@timi2020composition]. The idiom it
replaces is the one his 2014 post documents, mixins as parameterized classes taking the base as a
type parameter [@timi2014mixins]. Morris presented an alternative layering technique at DVCon US
2021, "Lay It On Me: Creating Layered Constraints"; this book cites it for its existence, having not
extracted its content [@morris2021constraints].

## SE origin and evidence

The SE original is the Gang of Four's Strategy: define a family of algorithms, encapsulate each one
and make them interchangeable [@gamma1994]. A constraint set is an odd algorithm, since the item
never calls the policy; the maxim from the same book, favour object composition over class
inheritance, transfers more cleanly.

Evidence tier: **contested**, which is the grade the ranked list in the research notes gives the
proposition that design patterns improve maintainability. The systematic review finds the evidence
base thin and the maintainability results mixed, naming Observer, Composite and Visitor among the
few patterns with any experimental support [@zhang2012patterns]. The controlled replication finds
the effect pattern-specific rather than uniform, with Observer and Decorator helping, Visitor
hurting comprehension and Abstract Factory neutral [@vokac2004patterns]. Strategy is measured in
neither, and no study in these notes measures any pattern applied to constraints.

Two things keep the entry above a bare preference. The failure it removes is reported by the
practitioner source that proposes the replacement [@timi2020composition], and the depth the idiom
builds is the one cost here with controlled support [@daly1996depth; @prechelt2003depth]. What is
not supported is that the policy shape is better than any other fix. One practitioner source reaches
this design, a second presents a different one [@morris2021constraints], and the case for this one
rests on the type explosion and the collisions being real, which the example demonstrates, rather
than on measured maintainability.
