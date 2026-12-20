---
id: agt-whole-driver-override
kind: smell
name: Whole-Driver Override
chapter: 7
layer: agents
se_principles: [duplicated-code, fragile-base-class, long-function]
fixes: []
fixed_by: [agt-driver-state-machine, agt-extension-point]
evidence: strong
se_origin: [juergens2009clones, mikhajlov1998fragile, fowler2018refactoring]
dv_known_uses: [siliconch2022patent, timi2015overrides]
---
## Symptom

A class declared `x_driver_variant extends x_driver` whose `run_phase` is a copy of its parent's
with a few lines changed. That is the smell in one line, and two things usually travel with it.

There is a sibling. `x_driver_err extends x_driver` sits beside `x_driver_slow extends x_driver`,
and all three `run_phase` bodies are the same body. Nothing in the language relates the copies, so
a reader must diff them to learn what a variant changes.

The parent's `run_phase` is long and holds a `case` on a state variable. That is what made copying
the only option: the method is the unit, and the part the variant disagrees with is a few lines
inside it with no name of its own.

## Why it happens in DV

One `run_phase` is where the methodology puts driver logic, and a vendor says so flatly. The
background section of a granted patent states that in UVM and OVM "the entire functional logic
shall be written inside the uvm_driver", so customization means overriding the whole driver
[@siliconch2022patent].

The factory then makes the whole-class swap the shortest path available. Replacing a type is one
call and needs no cooperation from the class being replaced, which is why it gets reached for. The
other extension surface, the callback chain, has a cost the same patent states, that callbacks
"compromise performance through hierarchical access overhead" [@siliconch2022patent], so the
engineer is choosing between two documented problems.

## Cost

The redundancy is stated by a vendor rather than inferred: the patent calls overriding whole
drivers "increased redundancy of the code with an increase in complexity" [@siliconch2022patent].

What that redundancy costs is the best-measured claim here. Juergens and colleagues found that
inconsistent changes to clones are frequent and that a measurable share of them are faults
[@juergens2009clones]. Two driver copies that must both receive a protocol fix are exactly that
setup, and nothing in SystemVerilog will report the copy that was missed.

The inheritance makes it worse rather than safer. The copy extends the class it copied, so a
change to the parent reaches the variant through the fields and helpers it still inherits while
the copied method goes on doing what it always did. Mikhajlov and Sekerinski formalise why
implementation inheritance breaks subclasses when the base changes [@mikhajlov1998fragile]. The
method that the copy makes long is also a smell in its own right, Long Function in Fowler's
catalog [@fowler2018refactoring].

The mechanism that invited the copy also cannot be aimed. Timi, writing as a practitioner on the
Verification Gentleman blog, describes the UVM type override as "an all or nothing approach that
suffers a bit in terms of flexibility" [@timi2015overrides]. A type override changes the type
everywhere it is created, so two instances of one agent that need to differ are not served by it.

## Worked example

`examples/agt-driver-state-machine/before.sv` is the smell in 69 lines. `link_driver.run_phase` is
20 lines whose `case` covers IDLE, ADDR, DATA and RESP. `link_driver_bad_resp extends link_driver`
copies all 20 of those lines and changes 2 of them, the assignment that samples the response and
the message macro that reports it. The file's closing comment names the multiplier: a second
variant copies the loop a third time, and a fix to the shared part is then three edits. `after.sv`
is the fixed form and the directory's `README.md` narrates the steps.

## Refactoring

Which pattern applies depends on what the variant changes. When it changes a phase of the
protocol, apply `agt-driver-state-machine`, Driver as Protocol State Machine, in four steps. Split
each `case` arm into its own state class. Make the loop generic, so it runs the current state and
asks it for the next one. Create the states through the factory, so a state can be replaced
without editing the driver. Then delete the copied subclass, replacing it with a subclass of the
one state it disagreed with.

When the variant changes behaviour that is not state-shaped, a retry policy or a logging step, the
answer is `agt-extension-point`, Documented Extension Point: publish the few named virtual hooks
that variant needs and let it override one of them.

## Detection hint

Flag a class extending `uvm_driver`, directly or through a chain, that overrides `run_phase` with
a body above a line threshold when its parent also defines `run_phase`. A clone detector run
across the inheritance chain finds the near-duplicate without a similarity threshold being tuned.
Two or more siblings overriding the same method of one parent is the stronger signal and needs no
similarity measure.
