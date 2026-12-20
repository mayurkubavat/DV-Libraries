---
id: seq-virtual-coordinator
kind: pattern
name: Virtual Sequence Coordinator
chapter: 8
layer: sequences
se_principles: [mediator, facade, dependency-direction]
fixes: [seq-layer-reach-through]
fixed_by: []
evidence: contested
se_origin: [gamma1994, zhang2012patterns]
dv_known_uses: [cummings2016vseq, edelman2020guidelines, aynsley2014easier]
example: examples/seq-virtual-coordinator
---
## Intent

Put cross-agent coordination in one virtual sequence that holds a sequencer handle per agent, so
that every per-agent sequence stays ignorant of the others and the test starts one thing.

## Problem and forces

The first test that needs two agents to act in a fixed order is written on the day the second
agent arrives. The CPU agent has to write a control register before the DMA agent may transfer,
and the ordering has to live somewhere. It lands wherever the engineer is standing, which is the
test, and it gets its handles by walking the hierarchy: `env.cpu_agt.drv`, `env.dma_agt.mon`,
`env.dma_agt.sqr`. That is the shape `seq-layer-reach-through` describes. Four forces hold it
there.

**The hierarchy is fully visible and a handle is one dot away.** UVM gives a test a handle to its
environment, and every level below names its children as public fields. Nothing in the language or
the base classes makes `env.cpu_agt.drv.ctrl` harder to write than the correct version, and at the
moment of writing it is shorter.

**The mechanism has a real threshold, so teams below it learn the habit.** Cummings and Bergeron
state when a virtual sequencer is required, and their answer is narrow: only with multiple driving
agents needing coordination [@cummings2016vseq]. A bench with one driving agent correctly does not
build one. The habit formed in that bench is then carried into the first bench that has two, where
it is wrong, and the reach-through is written before anyone asks whether the threshold has been
crossed.

**The guideline sets say where sequences go, not what they may touch.** Edelman and Spear
recommend putting multiple sequences into a virtual sequence, and the research note records
multiple top-level sequences outside a virtual sequence on the implicit anti-pattern list it reads
out of that paper [@edelman2020guidelines]. That rules out the flat form. It does not, by itself,
say that the virtual sequence must reach its agents through injected handles rather than through
paths, which is this entry's addition.

**The agents are the reusable unit and coordination dissolves them.** A sequence that holds
another agent's driver cannot be lifted into a bench where that agent is absent. The coupling is
invisible at the point of reuse, because the handle is a field like any other.

## Structure

Four roles.

A **virtual sequence** holds one sequencer handle per agent it coordinates, plus whatever it needs
to wait on, and owns the ordering. It is the only class in the stimulus that names more than one
agent.

A **per-agent sequence** holds exactly one sequencer, its own, and knows no other agent exists. It
is the unit that travels to another bench.

The **environment** is the wiring point. It builds the agents, builds the virtual sequence, and in
`connect_phase` assigns the sequencer handles, because a child's sub-components do not exist
during the parent's `build_phase`.

The **test** starts the virtual sequence. It names one handle below the environment and nothing
below that.

```systemverilog
class dma_vseq extends uvm_sequence#(bus_item);
  bus_sqr cpu_sqr; bus_sqr dma_sqr;
  task body();
    cpu_reg_write_seq w = cpu_reg_write_seq::type_id::create("w");
    dma_transfer_seq  x = dma_transfer_seq::type_id::create("x");
    w.sqr = cpu_sqr; w.body(); x.sqr = dma_sqr; x.body();
  endtask
endclass
```

The handles are fields the environment sets, not paths the sequence walks. That is the whole
difference, and it is why the sequence can be built into any environment that supplies two
sequencers.

## Worked example

`examples/seq-virtual-coordinator` holds the pair. In `before.sv`, the coordination is split
between `dma_test` and `dma_xfer_seq`, and four reach-throughs are marked `REACH 1 of 4` to
`REACH 4 of 4`. `dma_xfer_seq` holds a `bus_driver` belonging to the CPU agent and writes its
`ctrl` field. `dma_test` writes four paths through `env`, each naming two components below it:
`env.cpu_agt.drv` twice, `env.dma_agt.mon` once and `env.dma_agt.sqr` once.

`after.sv` applies the five steps the `README.md` narrates. `dma_vseq` holds `cpu_sqr` and
`dma_sqr` and nothing else, and its `body` runs `cpu_reg_write_seq` on one sequencer then
`dma_transfer_seq` on the other. Each per-agent sequence names one sequencer and no other agent.
`sys_env.connect_phase` sets both handles. `dma_test.run_phase` is one statement,
`env.vseq.body()`, which names one object below `env` and nothing below that. The four paths
become one, and the one that remains stops a level higher.

The two sides are 8 classes in 74 lines and 10 classes in 78. The after side pays for the change
in classes: it has three sequence classes where the before side has one. Both sides share a single
`bus_agent`, `bus_driver` and `bus_monitor` class rather than a pair of each, which kept both
under the line ceiling. Neither side models what makes a monitor sample, and `last_item`, the
monitor field the before side reached for, is still there in `after.sv` with no class reading it.
Where a bench needs the engine to signal completion rather than the register write simply
returning, the subscriber component that would carry it is named in a comment in `dma_vseq`.

## Consequences

The coordination becomes one readable class. A reviewer asking what order the agents act in reads
one `body()` rather than reconstructing it from a test, a sequence and four hierarchical paths.

The per-agent sequences become portable. `cpu_reg_write_seq` takes a sequencer and a data value,
so a bench with no DMA agent can run it unchanged.

The dependency direction becomes stable. The test depends on the environment, the environment
depends on the agents, and nothing depends back. In `before.sv` the reverse edge is real: the
sequence class cannot be compiled into a bench that lacks a `bus_driver` to hold.

The costs are a wiring step and a class. The environment gains a `connect_phase` that did not need
to exist, and the stimulus gains two more sequence classes, which is the count the worked example
records. A third cost is longer range: a virtual sequence that keeps absorbing coordination
becomes the largest class in the stimulus, which is `seq-god-sequence` in its cross-agent form,
and the fix there is to split by concern rather than to push the work back into the agents.

## When not to use it

One driving agent. Cummings and Bergeron are explicit that a virtual sequencer is required only
where multiple driving agents need coordination [@cummings2016vseq], and a single-agent bench that
builds one has added a class and a wiring step for nothing.

A data dependency between protocol layers rather than an ordering between peers. If the second
sequence needs the bytes the first produced, not merely the fact that it finished, the honest
shape is `seq-layered-sequencer`: an item type, a sequencer per layer and a translation component.
A virtual sequence that passes a queue between two peer sequences is a layering component wearing
the wrong name.

Synchronization that belongs to a checker. Waiting until a scoreboard has drained, or until a
model and a monitor agree, is not stimulus. Putting it in the virtual sequence gives the stimulus
a reason to know about the checking, which is the same coupling this entry removes, pointed the
other way.

## Smell it prevents

`seq-layer-reach-through`, Layer Reach-Through: a test or a sequence that reaches into a
component's internals through a hierarchical path, or holds a handle to a component belonging to
another agent. Giving the coordinating sequence the handles it needs removes the reason the paths
were written, which is that the coordination had no class of its own to live in.

## Known uses

Cummings and Bergeron publish the guidance the pattern rests on: the condition under which a
virtual sequencer is required, together with `m_sequencer` and `p_sequencer` semantics and macros
[@cummings2016vseq]. Edelman and Spear
recommend putting multiple sequences into a virtual sequence, one of thirteen numbered
recommendations in a vendor guideline paper [@edelman2020guidelines]. Easier UVM is a prescriptive
vendor-neutral set in 18 categories, two of them structure and sequences, whose representative
sequence rule is to keep sequences phase-unaware [@aynsley2014easier]; that rule is about phases
rather than about cross-agent reach, so reading it as support for keeping a sequence's
collaborators injected is this book's extension, not the paper's claim.

All three are guidance rather than measurement: none reports a bench before and after the change,
and the notes record no such comparison.

## SE origin and evidence

The origin is Mediator, the GoF pattern in which an object encapsulates how a set of objects
interact so that they need not refer to each other explicitly, with Facade supplying the second
half, a single entry point to a subsystem [@gamma1994]. The virtual sequence is both: it is the
mediator between agents that no longer name each other, and it is the one face the test starts.
The research notes already read UVM as a pattern catalog in disguise and name the sequencer and
driver handshake as a Mediator, so the mechanism is native to the framework rather than imported
into it.

Evidence tier: **contested**, and it is the pattern side that sets the grade. Design patterns as a
maintainability intervention are contested item 1 of the ranked list in the research notes, on the
strength of a systematic review that finds the evidence base thin, that only a few patterns have
any experimental support, and that results for maintainability are mixed
[@zhang2012patterns]. The note names Observer, Composite and Visitor among the few with
experimental support and does not name Mediator. Facade does not appear in these research notes at
all, so this entry uses it as a name for the shape rather than as a claim with evidence behind it.
The DV side is guidance from three papers and no measurement.

The smell this pattern fixes is graded strong, on item 5 of the same ranked list, and the two
grades are not in conflict. There is good evidence that the state `seq-layer-reach-through`
describes costs something, and thin evidence that this arrangement is the best way out. The
reason to act is strong, the shape of the action a conditional recommendation.
