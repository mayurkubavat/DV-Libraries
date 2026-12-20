---
id: cfg-mutable-after-build
kind: smell
name: Config Mutated After Build
chapter: 6
layer: configuration
se_principles: [mutable-data, global-data, race]
fixes: []
fixed_by: [cfg-typed-config]
evidence: moderate
se_origin: [fowler2018refactoring]
dv_known_uses: [prathik2024multiagent]
---
## Symptom

A component assigns to a configuration object outside `build_phase`, usually in a `run_phase`
after reset or link-up. The value records something the design told the testbench, not something a
test chose, and sequences read it whenever they happen to run, with no wait and no ordering. Two
signs travel with it: fields named `*_active`, `*_negotiated` or a `*_mode` the design determines,
and legal combinations recorded only in comments.

This is two of Fowler's smells at once [@fowler2018refactoring]. Mutable Data, because a field is
written from a second place at a time nobody wrote down, and readers of the earlier value cannot
tell they hold a stale one. Global Data, because the handle has been passed to every agent and
virtual sequence, so the set of possible writers is the whole subtree.

## Why it happens in DV

The configuration handle is already everywhere. Getting a negotiated fact from a physical layer
agent up to a virtual sequence needs a channel, and the only one already reaching both ends is the
config object. Writing a field costs one line; an analysis port or a dedicated state object costs
a class, a connection and a review.

UVM offers nothing that pushes back. There is no notion of a frozen object: `uvm_object` has no
read-only mode, no phase after which its fields are protected, and no message when one changes.

The invariants go missing for a different reason. SystemVerilog has the right construct, the
constraint block, and `cfg.randomize(null)` evaluates one against the current field values without
randomizing them. But constraints run only when something calls `randomize`, which a configuration
assembled field by field in `build_phase` never does, so the rules stay in comments.

## Cost

The race is the expensive part. A sequence reading a field another component writes in the same
time step gets whichever value the scheduler produced, so a test passes in one regression and
fails in the next with no source change, and the failing log names no dependency.
The invariant failure is slower to reach: an illegal combination runs, so the first symptom is
traffic that looks wrong, and the configuration is suspected only after the design is cleared.

The published evidence is indirect. Prathik and colleagues describe exactly this shape in a
production verification IP, one `vip_common_config` shared with every agent and the virtual
sequencer and written by the physical layer with the negotiated mode, and report it as part of a
successful architecture [@prathik2024multiagent]. The same paper reports that layer-based modular
implementation alone does not scale, because agents become bulky and difficult to maintain
[@prathik2024multiagent]. That is said of the agents; reading it across to the configuration
object is this book's extension.

## Worked example

`examples/cfg-typed-config/before.sv` shows the smell in fifty-five lines. One `vip_common_cfg`
holds four fields, the environment assigns a lane count the field's own comment rules out, and the
physical layer agent writes two fields at time 100 while the virtual sequence reads one of them in
that same time step. `after.sv` is the fixed form; the `README.md` narrates the steps.

## Refactoring

Apply `cfg-typed-config`, Typed Validated Configuration, in three steps. Move the rules from the
comments into a `validate()` that collects every violation and fails once, called from
`end_of_elaboration_phase` and nowhere else. Move every field written after `build_phase` into a
state object with exactly one writing component, leaving only what a test requested. Give each
reader a handle to that object and an explicit wait, so the scheduler no longer decides ordering.

## Detection hint

One grep finds most instances: an assignment whose left side is a member of a configuration handle
and which sits in a `run_phase`, a `body()` or any task rather than `build_phase`. A second pass
goes by name, flagging fields called `*_active`, `*_negotiated` or `*_mode` and checking who
writes them. For review rather than a script, a configuration class with legality rules in
comments and no method enforcing them is the same smell one step earlier. No testbench linter
surveyed for this book checks any of it.
