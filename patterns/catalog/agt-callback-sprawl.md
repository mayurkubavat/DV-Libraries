---
id: agt-callback-sprawl
kind: smell
name: Callback Sprawl
chapter: 7
layer: agents
se_principles: [speculative-generality, hidden-dependencies]
fixes: []
fixed_by: [agt-extension-point]
evidence: moderate
se_origin: [fowler2018refactoring, laigner2021di]
dv_known_uses: [kumar2015callbacks, siliconch2022patent]
---
## Symptom

A callback base class whose virtual methods outnumber the classes that override them. That is the
smell in one line, and three things usually travel with it.

Registration is scattered. The calls that attach a callback to a component sit in several files
and in different phases, so reading the component tells nobody which callbacks are attached to it
or how many.

Two callbacks touch one field. One reads a field of the transaction and another writes it, so what
the first one saw depends on the order the two were registered. That order is not undefined; it is
settled by which phase each registration call happens to sit in, which is exactly what makes the
dependency hidden, because neither call mentions the other or the phase.

Some hooks have no overriders at all, and some of those are called by nothing either. They were
added for a user who has not arrived.

## Why it happens in DV

Callbacks are the mechanism that fits the situation. They add behaviour to logic that already
exists and already runs, which is what a user of a released component needs, and the alternative
Kumar and colleagues put beside them, factory type substitution, happens before the component is
built [@kumar2015callbacks]. A vendor's patent background names the same two and states a cost for
each [@siliconch2022patent]. An author reaching for callbacks is choosing correctly for the
situation; what is missing is a limit on how many.

The other half is that a hook is free when it is written. Adding one is an empty virtual method in
the base class and one loop line in the component, and neither fails a review or a regression.
Nothing charges for it until somebody has to read the class and work out which hooks matter. That
observation is this book's rather than a source's.

## Cost

The unused hooks are Speculative Generality, which Fowler's catalog defines as hooks and abstract
classes that exist in case and are used once or never [@fowler2018refactoring]. Each one is a
public method on a released class, so it cannot be withdrawn without breaking a user who may
already have overridden it.

The chain costs simulation time, according to the party with the most access to the numbers and
the least incentive to publish them. The background section of a granted patent states that
callbacks "compromise performance through hierarchical access overhead" [@siliconch2022patent].
That is a vendor's assertion with no measurement behind it, and it is reported here as a claim.

The dependency on registration order is hidden. Laigner and colleagues catalog twelve dependency
injection anti-patterns, hidden dependencies through globals among them, and find that bad
injection increases coupling rather than reducing it [@laigner2021di]. A callback registered in a
test and executed inside a driver has that shape: the driver's behaviour depends on something no
line of the driver names. The mapping from their catalog to a callback queue is this book's, not
theirs.

## Worked example

`examples/agt-extension-point/before.sv` is the smell in 78 lines. `axi_cb` declares 7 hook
methods and `axi_driver.run_phase` calls 3 of them through a `foreach` over an `axi_cb cbs[$]`
queue. Only 2 of those 3 have an overrider: `pre_addr` has none, and the other 4 are called by
nothing and overridden by nothing. Two concrete callbacks are registered from 2 places,
`axi_env.build_phase` and `axi_test.end_of_elaboration_phase`, and their `on_beat` methods
disagree about `it.data`: one reads the field and the other overwrites it, and which of them runs
first follows from those two phases rather than from either call. `after.sv` keeps the 2 hooks
that had overriders and the directory's `README.md` narrates the steps.

## Refactoring

Apply `agt-extension-point`, Documented Extension Point, in four steps.

List the hooks that something actually overrides anywhere in the repository. Keep those, as
virtual methods on the component itself, each carrying a written contract saying when it is called
and what it may change. Delete the base class, the queue and every registration site. Where one
instance needs two independent customizations, which a subclass cannot give it, compose policy
objects that a hook delegates to rather than restoring the chain.

## Detection hint

Flag a callback class with more virtual methods than there are classes extending it, and flag any
hook with zero overriders in the repository. Registration calls outside `build_phase` are the
second signal, because a callback attached in a later phase is one the component's own
construction cannot account for. Counting registration sites per component is cheap and needs no
similarity measure.
