---
id: agt-driver-state-machine
kind: pattern
name: Driver as Protocol State Machine
chapter: 7
layer: agents
se_principles: [state-pattern, open-closed, composition-over-inheritance]
fixes: [agt-whole-driver-override]
fixed_by: []
evidence: contested
se_origin: [gamma1994, zhang2012patterns, vokac2004patterns, kerievsky2004refactoring]
dv_known_uses: [siliconch2022patent, tomusilovic2017fsm, tomusilovic2018patterns]
example: examples/agt-driver-state-machine
---
## Intent

Give each protocol state its own class, so that customizing one state does not mean owning a copy
of the driver.

## Problem and forces

A driver written the ordinary way is one `run_phase` holding one loop, and the loop holds the
whole protocol. In `before.sv` that is a 20-line `run_phase` whose `case (state)` has an arm for
IDLE, ADDR, DATA and RESP. Nothing is wrong with it until somebody wants one arm to behave
differently. Three forces then make the obvious answer expensive.

**The whole class is the smallest replaceable unit.** The factory substitutes one type for
another, and the type it can substitute here is the driver, because the driver is the only class
the protocol lives in. A vendor states the problem in the background section of a granted patent:
in UVM and OVM "the entire functional logic shall be written inside the uvm_driver", so
customization means overriding the whole driver, which the patent calls "increased redundancy of
the code" [@siliconch2022patent]. The patent is not a measurement. It is a filing describing the
state of the art before claiming an improvement, and the improvement it claims is a State-pattern
decomposition.

**The documented alternative has its own stated cost.** The other extension surface UVM offers is
the callback chain, and the same patent background rejects it: callbacks "compromise performance
through hierarchical access overhead" [@siliconch2022patent]. That is one vendor's assertion with
no measurement behind it, reported here as a claim rather than a number. What matters is that a
practitioner with both mechanisms judged both too costly and built a third thing.

**Adding a state and changing a state are the same edit.** While the protocol lives in one `case`,
a new state is a new arm in the method every other state shares, so growth and variation compete
for the same lines. Tomusilovic and Minovic model finite-state machines with State and three other
patterns, and their claim for the decomposition is precisely this one, that it localizes change
when states are added [@tomusilovic2017fsm]. They claim it rather than measure it, which is the
condition of most of the DV pattern literature.

## Structure

Four roles. The **state interface** is an abstract base, `link_state`, with two pure virtual
members: `run`, which performs the state's protocol activity, and `next`, which returns the state
that follows. A **concrete state** is one class per protocol state, and each is the whole of what
a user might want to replace. The **driver is the context**: it creates the transaction, holds the
shared context and the states in an associative array keyed by name, and runs a loop that names
no state except the one it starts in. The **factory** creates the states in the driver's
`build_phase`, which makes a state replaceable without editing the driver.

```systemverilog
task run_phase(uvm_phase phase);
  link_item it = link_item::type_id::create("it"); link_state st = states["IDLE"];
  forever begin
    st.run(this, it); st = st.next(this);
  end
endtask
```

One detail carries weight. `next` looks its answer up in the driver's array rather than holding a
handle, so replacing an entry redirects the machine at the next transition rather than only at
start-up. The driver keeps whatever spans states, the beat counter here.

## Worked example

`examples/agt-driver-state-machine` holds the pair. `before.sv` is `link_driver` with that 20-line
`run_phase` and, below it, `link_driver_bad_resp extends link_driver`. That subclass injects a bad
response by redeclaring `run_phase` and copying all 20 lines. Two copied lines differ: the
assignment that samples the response, and the message macro that reports it. The file's closing
comment makes the multiplier explicit: a second variant copies the loop a third time.

`after.sv` applies the four steps the directory's `README.md` narrates. Each `case` arm becomes a
class extending `link_state`: `idle_state`, `addr_state`, `data_state` and `resp_state`, and
`run_phase` becomes the six lines above. The driver's `build_phase` fills `states` through
`type_id::create`. The copied subclass is deleted, and `bad_resp_state extends resp_state`
replaces it, 5 lines holding a constructor and the one overriding method.

The two counts to compare are the variant's. In `before.sv` it is 20 copied lines to change 2, and
in `after.sv` a 5-line class overriding the one method it disagrees with, with `link_driver` not
subclassed at all. The whole-file cost is visible too: 3 classes become 9.

The stub has no factory override API and its `get_type()` returns null, so `after.sv` names the
real call in a comment and demonstrates the swap by assigning `drv.states["RESP"]`, the half that
compiles. Both forms leave `link_driver` untouched.

## Consequences

The unit of override becomes the state. A user who disagrees with one phase ships one small class,
and everything they did not mention keeps working, including later fixes to it. The driver becomes
closed to modification in the sense the open-closed principle means: a new state is a new class
and one more entry in `build_phase`, not an edit to the loop.

The costs are real and this entry does not net them out. The class count goes up by six in an
example of four states. The state handoff becomes explicit and therefore breakable: a `next`
returning the wrong key is a bug the `case` version could not have, since the compiler checks an
enum arm and does not check a string key. A transaction spanning states needs somewhere to live,
so the driver grows a shared context every state can write, and a state that corrupts it is harder
to find than a line in one method. Finally, the protocol is no longer readable in one place: what
was 20 consecutive lines is now four class bodies and a lookup table.

## When not to use it

A driver with two states and no variant request does not earn it. Kerievsky argues that patterns
should be refactored toward under the pressure of a real smell rather than designed in up front,
and that introduction is the standard citation for pattern overuse [@kerievsky2004refactoring].
The trigger this entry recommends is the second variant, not the first: one subclass that copies a
loop is a duplication a reviewer can see and live with, and two is where the copies start
diverging.

Protocols where states are not the axis of variation do not earn it either. If what users want to
change is a timing number, a width or a burst length, the variation belongs in a configuration
object and a state hierarchy absorbs none of it. Ask whether the customization request names a
phase of the protocol. If it does not, this is the wrong pattern for it.

Very high transaction rates are the third case, and this book has not measured it. Each transition
here is a virtual method call and an associative array lookup where the `case` version was a jump.
The patent asserts that callbacks cost enough to matter [@siliconch2022patent], so dispatch
overhead in a driver is the kind of thing practitioners count, but nothing surveyed measures the
State version.

## Smell it prevents

`agt-whole-driver-override`, Whole-Driver Override: a driver subclass whose `run_phase` is a copy
of its parent's with a few lines changed, and a sibling beside it that is another copy. Once every
state is its own class, the variant has something smaller than the driver to extend and the copy
has no reason to exist.

## Known uses

The patent is the clearest known use. It describes the decomposition this entry recommends and the
reason: one class per protocol state, users extending individual states for error injection,
arrived at because overriding the whole driver and chaining callbacks were both judged too
expensive [@siliconch2022patent]. Tomusilovic and Minovic apply State, Singleton, Mediator and
Template Method to finite-state machines on the stimulus and checking sides, claiming better
maintainability from localizing change when states are added [@tomusilovic2017fsm]. Tomusilovic
and Arbel implement twelve GoF patterns in a UVM environment, State among them, each tied to
modelling a feature of the design under test, and claim that the patterns with their UML diagrams
make the code more readable and easier to document [@tomusilovic2018patterns]. All three describe
practice. None reports a controlled comparison against the `case` version.

## SE origin and evidence

The origin is State, one of the twenty-three patterns collected by Gamma and colleagues
[@gamma1994]. The shape is the one used here: behaviour changes with internal state because each
state is an object.

Evidence tier: **contested**, which is contested item 1 of the ranked list in the research notes,
design patterns as a maintainability improvement. Zhang and Budgen's systematic review finds the
experimental evidence base thin, reports that only a few patterns have any experimental support,
and finds the maintainability results mixed [@zhang2012patterns]. The patterns it names as having
support are Observer, Composite and Visitor. State is not among those named, which is worth saying
plainly here. Vokac and colleagues' replication is why the grade is not simply negative: the
effect is pattern-specific rather than uniform, with Observer and Decorator helping, Visitor
hurting comprehension and Abstract Factory neutral [@vokac2004patterns]. A result about Visitor is
not a result about State, in either direction.

What holds the recommendation up is therefore not measurement. It is that a vendor reached this
design under a cost the filing was willing to describe [@siliconch2022patent], and that two DV
papers report using it [@tomusilovic2017fsm; @tomusilovic2018patterns]. That is evidence a
practitioner under real pressure chose it, not evidence it works better, which is why the entry
pairs the recommendation with Kerievsky's condition that the smell arrive first
[@kerievsky2004refactoring].

The smell this pattern removes is graded higher and separately. Whole-Driver Override rests on
strong items 1 and 4 of the same ranked list, that inconsistent clone changes cause faults and
that composition is the supported response to implementation inheritance. The first is measured
and the second is formal, which is a firmer footing than this pattern's own.
