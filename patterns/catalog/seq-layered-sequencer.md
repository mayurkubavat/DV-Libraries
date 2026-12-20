---
id: seq-layered-sequencer
kind: pattern
name: Layered Sequencer
chapter: 8
layer: sequences
se_principles: [layers, separation-of-concerns, single-responsibility]
fixes: [seq-god-sequence]
fixed_by: []
evidence: moderate
se_origin: [buschmann1996posa, sjoberg2013smells, fowler2018refactoring]
dv_known_uses: [edelman2010layering, thomson2017layering, varghese2016sequences]
example: examples/seq-layered-sequencer
---
## Intent

Split stimulus into one sequence per protocol layer, with a translation component between adjacent
layers, so each layer's format lives in one class and the test starts one sequence at the top.

## Problem and forces

A protocol stack arrives one layer at a time, and so does the sequence that drives it. The first
version pushes bytes. The next wraps them into frames, the one after that puts a packet header on
the front, and every addition is a few more lines inside the same `body()`, because everything the
new layer needs is already a local variable there. The result is one class that owns three wire
formats, the packet header, the frame with its CRC, and the link byte with its `sop` flag, and
carries four knobs from the two protocol layers it spans. The raw payload is not counted; it is a
byte queue with no format of its own. That is the shape `seq-god-sequence` describes.
Four forces hold it in place.

**Everything the next layer needs is already in scope.** In `before.sv` the payload is one queue,
the packet is a second queue holding three header bytes and a copy of that one, and the frame loop
pops from the second. Adding a layer costs one block. Extracting one costs an item class, a
sequencer, a component and a decision about which side pulls.

**Size is the cost, and the sequence is where the size collects.** The ranked list in the research
notes puts size and complexity dominating maintenance effort among its strong results, resting in
part on the finding that smell effects on effort were small once file size was controlled, and on
that study's recommendation to limit size rather than police individual smells
[@sjoberg2013smells]. That is the argument for splitting the sequence, and it holds whether or not
the split is along protocol layers.

**One format, several edit sites.** The packet header in `before.sv` is written in three places in
one `body()`: the bytes pushed onto the queue, the header length in the frame-count
arithmetic, and that length again in the condition that sets `sop`. Changing it means finding
all three. Fowler and Beck's chapter 3 catalog names both halves of this, Divergent Change for the
class that is edited for several unrelated reasons and Shotgun Surgery for the edit that has to be
made in several places at once [@fowler2018refactoring].

**The mechanism is already published.** Layering has a
practitioner literature that starts in OVM with a component that translates between two levels of
stimulus [@edelman2010layering], continues with an approach built on sequence items
[@thomson2017layering], and reaches a three-layer production stack reused from IP to SoC
[@varghese2016sequences]. The research note on practitioner literature calls layering the one DV
pattern with a mature literature and tells the catalog to cite it and move on; that judgment is the
note's, not any paper's finding.

## Structure

Five roles. A **layer item** per layer, carrying that layer's fields and, where the layer converts
into the one below it, the single function that does the conversion. A **layer sequence** per
layer, holding only that layer's knobs and putting its items onto its own sequencer. A **layer
sequencer** per layer, where the handoff happens. A **translation component** between two
adjacent layers, which pulls one upper item, converts it, and runs the lower sequence over the
result. A **top test**, which starts the topmost sequence and sets only that layer's knobs.

The whole pattern fits in the translation component:

```systemverilog
class pkt_to_frame_layer extends uvm_component;
  pkt_sequencer up; frame_sequencer down;
  task run_phase(uvm_phase phase);
    pkt_item p; bit [7:0] b[$]; frame_seq fs;
    forever begin up.get(p); p.serialize(b); fs = frame_seq::type_id::create("fs");
      fs.src = b; fs.sqr = down; fs.body(); end
  endtask
endclass
```

It is a component rather than a task inside a sequence because it runs as long as the test does,
pulling when the upper layer produces and blocking when it does not. Edelman and
colleagues make the same choice, avoiding exotic connectivity, extended components and factory use
[@edelman2010layering].

## Worked example

`examples/seq-layered-sequencer` holds the pair. In `before.sv`, `big_traffic_seq.body` does three
things, marked `SMELL, concern 1 of 3` through `3 of 3`: it builds the packet from a payload and a
header, fragments it into frames with a CRC, and pushes the link bytes. The first two are protocol
layers, the third the byte framing. The class carries four knobs, two per layer, and
`eth_test` sets three of the four. The packet header appears three times in the one
body, marked `HEADER 1 of 3` to `HEADER 3 of 3`.

`after.sv` applies the five steps the `README.md` narrates. `pkt_seq` produces a
`pkt_item` and keeps the two packet knobs. `frame_seq` fragments bytes, computes the CRC and keeps
the two frame knobs. `pkt_to_frame_layer` sits between their two sequencers. The packet header
format moves into `pkt_item.serialize`, so two of the three edit sites become one class; the third,
the `sop` test, belongs to the byte layer `after.sv` does not model. `eth_test` starts `pkt_seq`
and sets one knob.

The two sides are 4 classes in 65 lines and 7 classes in 79. The third concern has no counterpart:
`before.sv` ends at a byte item and `after.sv` at a frame item, because the byte-level driver is
left out of both. The after side models one layer fewer, which flatters its class count.

## Consequences

Each layer becomes exercisable alone. `frame_seq` takes a byte queue and a sequencer, so
fragmenting a known payload is one object and one call, with no packet construction first.

The upper layers become portable. Varghese reports a three-layer stack of register, functional and
user sequences generated from a C specification capture and reused from IP to SoC and on to
software, and claims a 5x effort reduction; that figure is the paper's own report and not an
independent measurement [@varghese2016sequences]. Thomson and Yu publish a layering
approach built on UVM sequence items [@thomson2017layering]; the research note records that paper
by title and venue only, so it supports only that the approach was published.

The costs are structural and POSA states them for the general case: cascades of changes, lower
efficiency, and the difficulty of the right granularity
[@buschmann1996posa]. Two are specific in DV. Every boundary is a queue, so back-pressure has to be
decided at each one, and the example ducks it: `q_sequencer.put` never blocks, so only `get` ever
waits. End of test is the harder half: objections must be raised and dropped at every layer, or
a bench finishes with items still sitting in an intermediate sequencer. This is where layered
benches leak, and neither the observation nor its frequency is measured by the three cited papers.

## When not to use it

A single-layer protocol has nothing to split: one sequence producing the only item type does not
become clearer by gaining a component that converts it to itself.

A two-layer case where the conversion is a function. If the upper layer is a few fields that
flatten into the lower item with no timing of its own, a lower-layer sequence calling a helper
function is smaller than an item, a sequencer, a component and a handoff. The example's
`pkt_item.serialize` is close to that line, and it stays a separate layer only because the frame
layer fragments, which needs its own loop and its own knob.

The reactive case is the real exclusion. Where the lower layer's next stimulus depends on what the
upper layer saw at a particular moment, a pull model cannot express it: the translation component
has handed the frame sequence its bytes and cannot reach back. A shared context
object, or a virtual sequence coordinating both sequencers (`seq-virtual-coordinator`), is the
honest answer, and the layering component is the wrong shape.

## Smell it prevents

`seq-god-sequence`, God Sequence: one sequence whose `body()` spans every layer of the protocol,
carrying their knobs together and writing at least one format in more than one place. Giving each
layer its own sequence and putting a component between them removes the reason the single body
existed, which is that everything it needed was in scope.

## Known uses

Edelman and colleagues publish the original form, a layering component for OVM stimulus that the
research note records as avoiding exotic connectivity, extended components and factory use
[@edelman2010layering]. Thomson and Yu publish a simplified approach that layers protocol
verification using UVM sequence items [@thomson2017layering]. Varghese reports the largest case, a
three-layer register, functional and user stack carried from IP to SoC to software
[@varghese2016sequences]. All three are DVCon papers describing their authors' own practice, and
the research notes record no comparison against an unlayered bench.

## SE origin and evidence

The origin is Layers, the POSA architectural pattern that structures a system into groups of
subtasks at particular levels of abstraction, with the same book supplying the liability list this
entry uses in Consequences [@buschmann1996posa]. The smell side has its own origin in the chapter 3
catalog, where Divergent Change and Shotgun Surgery name what one class holding several formats
does to an edit [@fowler2018refactoring].

Evidence tier: **moderate**, and the two halves of the entry earn it differently. The reason to
split is item 2 of the ranked list in the research notes, size and complexity dominating
maintenance effort, which is a strong result and the best-supported argument for keeping a class
small [@sjoberg2013smells]. What that evidence does not say is that the split should follow
protocol layers. The Layers pattern itself is not measured anywhere in these notes, and the ranked
list puts design patterns as a maintainability intervention among its contested items. The DV side
is practitioner report, not measurement: three DVCon papers describing working benches
[@edelman2010layering; @thomson2017layering; @varghese2016sequences], with the only number among
them, a 5x effort reduction, reported by the paper about its own programme. Strong on why to split,
unmeasured on splitting this way, which is moderate.
