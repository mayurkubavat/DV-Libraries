---
id: seq-god-sequence
kind: smell
name: God Sequence
chapter: 8
layer: sequences
se_principles: [long-function, the-blob, eager-test]
fixes: []
fixed_by: [seq-layered-sequencer]
evidence: strong
se_origin: [fowler2018refactoring, brown1998antipatterns, sjoberg2013smells,
  vandeursen2001testsmells]
dv_known_uses: [edelman2010layering, edelman2020guidelines]
---
## Symptom

A `body()` past a hundred lines is the first sign, and on its own only a long function. Three more
make it this smell.

The sequence carries a field for every layer's knobs. A payload length, a protocol type, an MTU and
a CRC enable on one class means it decides for two protocol layers at once.

A change to one format touches several places inside the one body: where the bytes are built, where
a length is computed from it, and where a flag marks it.

The test starts one sequence that does everything. What it can vary is whatever the sequence
exposed as a field, so it sets knobs belonging to layers it should never name.

## Why it happens in DV

The first test becomes the sequence. A bench is brought up at the lowest layer, and each feature is
added where the last one sits. Everything the new layer needs is a local
variable in that body already, so adding is cheap and extracting is not.

UVM makes the sequence the convenient procedural home. It is the one place where imperative code
with loops, queues and delays is expected, so work with no owner lands there. Edelman and Spear
recommend that sequences be given user-defined virtual methods with arguments rather than by fields
alone [@edelman2020guidelines]; the note records that
recommendation, and reading this smell as what happens in its absence is this book's inference, not
the paper's claim.

Splitting costs a component, and UVM does not hand you one. The published fix is a layering
component that pulls from the upper sequencer and drives the lower [@edelman2010layering], which
means an item class, a sequencer and a decision about which side pulls. On the day the
feature is due, the block inside `body()` is cheaper.

## Cost

Fowler and Beck's chapter 3 catalog supplies Long Function for the body and Large Class for the
knobs it accumulates [@fowler2018refactoring], and one class holding the protocol, the policy and
the state is what Brown and colleagues call The Blob [@brown1998antipatterns].

The measured cost is size. Item 2 of the ranked list in the research notes is that size and
complexity dominate maintenance effort, resting in part on the finding that smell effects on effort
were small once file size was controlled [@sjoberg2013smells]. That grades this smell, whose
defining property is that it is the largest class in the stimulus.

The test-smell form is Eager Test, one test that exercises everything at once
[@vandeursen2001testsmells]. The research note maps it into DV as a single `run_phase` doing reset,
configuration, traffic and error injection; carrying that across to a sequence `body()` spanning
protocol layers is a further step, this book's rather than the note's.

## Worked example

`examples/seq-layered-sequencer/before.sv` is the smell in 65 lines, short of the hundred-line
symptom, so the shape shows and not the length. `big_traffic_seq.body` does three things, marked
`SMELL, concern 1 of 3` through `3 of 3`: it builds the packet from a payload and a header,
fragments it into frames with a CRC, and pushes the link bytes. The first two are protocol layers,
the third the byte framing. The class carries four knobs, two per protocol layer, and `eth_test`
sets three of the four. The packet header is written in three places in that one body, marked
`HEADER 1 of 3` to `HEADER 3 of 3`. `after.sv` is the fixed form and the `README.md` has the steps.

## Refactoring

Apply `seq-layered-sequencer`, Layered Sequencer, in five steps. List the concerns in `body()`; the
example has three, two of them protocol layers. Give each layer its own item and sequence. Move
each knob to the sequence that owns it. Move each wire format into one class, which collapses
two of the example's three header edit sites into one; the third belongs to the byte layer the
fixed form drops. Introduce the translation component between the two sequencers, and
make the test start the top sequence and set only its own knobs.

## Detection hint

Three checks. Flag a `body()` above the project's line threshold.
Flag a `uvm_sequence` subclass that constructs more than one sequence-item type inside `body()`,
which is the structural form and needs no threshold. Flag a sequence whose fields are named after
two different protocol layers, which needs a per-project name list and is the weakest of the three.

The second check misses the example's `before.sv`, whose intermediate layers are byte queues, not
items. That is the harder form to detect.
