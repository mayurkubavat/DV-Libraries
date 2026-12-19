---
id: seq-test-that-cannot-fail
kind: smell
name: Test That Cannot Fail
chapter: 8
layer: sequences
se_principles: [assertion-roulette, missing-assertion, indirect-testing]
fixes: []
fixed_by: [seq-test-intent-oracle]
evidence: strong
se_origin: [vandeursen2001testsmells, spadini2018testsmells, bavota2015testsmells]
dv_known_uses: [larson2014testquality, sokorac2016testing]
---
## Symptom

A test that passes when its sequence sends nothing. Three signs travel with it.

A scoreboard that compares zero items and reports success. Its compare is guarded on having both
sides of a transaction, correctly, so an empty run leaves the guard untaken and the component
silent.

A run whose entire output is the absence of an error. Nothing in the log says how many
transactions were driven, observed or compared, so a run that did the work and a run that did
nothing produce the same summary.

Expectations that live in the engineer's head. Ask why the test exists and the answer is a
sentence about back-to-back interrupts; read the test and only the stimulus is there.

## Why it happens in DV

The verdict is an absence. A UVM test fails when some component prints a `uvm_error`, so no
component reached means no error printed means pass. Nothing has to go wrong for a test to be
useless; it is enough that nothing goes at all.

Constrained-random hides emptiness. A constraint tightened for a good reason elsewhere, a weight
set to zero: each leaves a legal, well-formed run that exercises less than the day before, and no
test changed, so there is no diff to review.

Regressions reward green. A test that has stopped failing looks exactly like a test that was
fixed, and the list that gets attention is the list of failures.

## Cost

Larson names the mechanism from the DV side. His tests declare which assertions they expect to
exercise so that a test no longer hitting them fails "in much the same manner as when the design
is broken" [@larson2014testquality]; the smell is what that arrangement exists to remove. The
scale comes from Sokorac, who measured a CPU memory-subsystem testbench at 310,000 lines and, on
industry defect rates, expects 3,000 to 6,000 bugs in it, noting that shipping untested software
of that size "would be unthinkable" in the software industry [@sokorac2016testing]. A test that
has quietly stopped testing is the one bug in that population that no failing simulation reports.

The software literature measures the family rather than this member. The original test-smell
catalog names eleven smells and a test that checks nothing is not among them; its nearest names,
Assertion Roulette and Indirect Testing, are recorded in the research note by name alone
[@vandeursen2001testsmells], so reading either onto this smell is this entry's own and the fit is
loose. What transfers is the measured harm. Bavota and colleagues found a smell in 86 percent of
the JUnit classes they surveyed and comprehension about 30 percent better on smell-free tests in a
controlled experiment [@bavota2015testsmells]. Spadini and colleagues found smelly tests more
change- and defect-prone and the production code they exercise more defect-prone, singling out
Indirect Testing and Eager Test [@spadini2018testsmells].

The cost no study measures matters most here. A passing test is an argument for signing off a
design, and this one has nothing behind it.

## Worked example

`examples/seq-test-intent-oracle/before.sv` is the smell in 5 classes and 66 lines. An
interrupt-controller test runs 8 items through `irq_seq`, but the item's mask constraint has been
tightened to the single value `4'h0`, so no source requests, the monitor publishes nothing, the
scoreboard's compare is never reached and the run prints no `uvm_error`. Three SMELL comments mark
the constraint, the starved compare and the test that declares nothing. `after.sv` is the fixed
form and the `README.md` has the steps.

## Refactoring

Apply `seq-test-intent-oracle`, Test-Intent Oracle, in four steps. Write down what the run must
observe, which is three things in the example. Add an intent tracker holding a declared minimum
and an observed count per name, failing once per name that falls short. Call its `hit` at the
points that already see those things, the monitor where it samples and publishes and the
scoreboard where it compares. Declare the minimums in the test before the stimulus starts.

## Detection hint

Three checks, none exact. Report the scoreboard's compare count at the end of every test and flag
zero, which costs one line per scoreboard and catches the common case. Flag a test whose
components can raise a `uvm_error` only on a path an empty run never takes. Flag a regression log
with no count of items driven or compared, which cannot distinguish the two runs at all.

A test that compares one item passes all three, which is why the fix declares a minimum rather
than a presence.
