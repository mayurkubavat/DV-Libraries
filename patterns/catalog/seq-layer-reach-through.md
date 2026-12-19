---
id: seq-layer-reach-through
kind: smell
name: Layer Reach-Through
chapter: 8
layer: sequences
se_principles: [feature-envy, inappropriate-intimacy, dependency-direction]
fixes: []
fixed_by: [seq-virtual-coordinator]
evidence: strong
se_origin: [fowler2018refactoring, khomh2009smells, palomba2018smells]
dv_known_uses: [cummings2016vseq, edelman2020guidelines]
---
## Symptom

A hierarchical path inside a test or a sequence naming a component two or more levels down,
`env.cpu_agt.drv.vif` being the classic one. Three more signs travel with it.

A sequence holds a handle to a component that is not its own sequencer. The coupling is invisible
until the sequence is reused where that component is absent.

A `uvm_component` subclass names a test type, reversing the dependency the hierarchy declares: the
test builds the environment, so the environment may not know which test built it.

A `p_sequencer` cast used to reach sideways rather than to the sequence's own sequencer. Its
semantics are documented by Cummings and Bergeron [@cummings2016vseq], but a cast that goes
looking for a sibling agent is a path in disguise.

## Why it happens in DV

The hierarchy is fully visible and nothing hides it. A test holds its environment, the environment
names its agents as public fields, and each agent its driver, monitor and sequencer. Nothing
enforces a boundary, so the right version and the wrong one differ only in care.

A handle is one dot away and the alternative is not. Injecting a sequencer means a field, an
assignment in the environment's `connect_phase`, and knowing that a child's sub-components do not
exist during the parent's `build_phase`. Writing `env.dma_agt.sqr` in the test needs none of that.

The first cross-agent test is written in a hurry. Before it the bench had one driving agent, so it
has no coordination class and no precedent for one. Edelman and Spear recommend putting
multiple sequences into a virtual sequence, and the research note reads multiple top-level
sequences outside one as sitting on that paper's implicit anti-pattern list
[@edelman2020guidelines]. This smell fills that gap.

## Cost

Fowler and Beck's chapter 3 catalog names Feature Envy, the method more interested in another
class than in the one it lives in [@fowler2018refactoring]. The note records that catalog by an
abridged list, so this entry rests the mutual case on Feature Envy rather than a second smell.

The measured cost is change- and fault-proneness. Khomh and colleagues tracked 29 smells across
releases of Azureus and Eclipse and found smelly classes more change-prone [@khomh2009smells].
Palomba and colleagues validated 17,350 smell instances over 395 releases of 30 projects and found
smelly classes higher on change- and fault-proneness [@palomba2018smells]. Item 5 of the ranked
list in the research notes grades that pair strong and adds that the effect is smaller than
folklore once size is accounted for. This smell adds no size, so this entry reads the correction as
leaving it standing, an inference neither the note nor either study makes.

The third cost is that nothing catches it. The research note on AI and standards lists eight
structural concerns no published SystemVerilog or UVM checker measures today, and its second is
coupling across layers, sequences or tests that reach into component internals, or components that
depend on a specific test class. That list is the note's own, offered as candidate rules, not a
published finding.

## Worked example

`examples/seq-virtual-coordinator/before.sv` is the smell in 74 lines. The coordination of a CPU
agent and a DMA agent is split between `dma_test` and `dma_xfer_seq`, and the four reach-throughs
are marked `REACH 1 of 4` to `REACH 4 of 4`. `dma_xfer_seq` holds a `bus_driver` belonging to the
CPU agent and writes its `ctrl`. `dma_test` writes four paths through `env`, each naming two
components below it: `env.cpu_agt.drv` twice, `env.dma_agt.mon` once and `env.dma_agt.sqr` once.
`after.sv` is the fixed form and `README.md` has the steps.

## Refactoring

Apply `seq-virtual-coordinator`, Virtual Sequence Coordinator, in four steps. List every
cross-agent reference, which in the example is four paths plus one foreign handle. Give the
coordinating sequence the sequencer handles it needs as fields. Move the ordering into that
sequence's `body()`. Delete the reach-throughs and wire the handles in the environment's
`connect_phase`, leaving the test starting one sequence.

## Detection hint

Two checks. Flag a path inside a `uvm_sequence` or `uvm_test` subclass that names two or more
component handles below the environment handle. Matching text rather than types costs false
positives: the fixed example's `env.vseq.body()` has two dots below `env` and is correct, because
the second name is a method, not a component.

Flag a `uvm_component` subclass that names a type ending in `_test`, the reversed dependency and
the cheaper check since it needs no hierarchy model. Neither finds a sequence holding a foreign
component handle, because the field's type does not say which agent owns the object. That is the
harder form.
