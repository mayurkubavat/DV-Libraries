---
id: seq-test-intent-oracle
kind: pattern
name: Test-Intent Oracle
chapter: 8
layer: sequences
se_principles: [assert-first, test-oracle, self-checking-test]
fixes: [seq-test-that-cannot-fail]
fixed_by: []
evidence: moderate
se_origin: [beck2002tdd, meszaros2007xunit, bavota2015testsmells, spadini2018testsmells]
dv_known_uses: [larson2014testquality, sokorac2016testing, rensch2016verify]
example: examples/seq-test-intent-oracle
---
## Intent

Have a test declare the observations it must make before it runs, and fail the run that makes
fewer, so a test that has stopped exercising the design fails the way a broken design does.

## Problem and forces

A constrained-random test passes by default. Its verdict is the absence of a `uvm_error` from a
component downstream of stimulus the test never inspects. Nothing in UVM asks a test what it
expected to see, so a test that sent nothing and a test that hit its target print the same green
line. Four forces hold that arrangement in place.

**A starved scoreboard is silent, and correctly so.** The compare in this entry's example runs only
when both the expected and the observed side hold an item. A scoreboard that errored on an empty
queue would fail every test that ends between transactions. The cost of the right guard is that
zero compares and a thousand correct compares report the same result.

**A constraint edit can empty a test without touching the test.** The tightening that makes the
example's mask constant is the kind of change made for a good local reason in a file the test's
author does not open, and its effect on what the test exercises is visible nowhere.

**There is enough testbench code for this to be happening now.** Sokorac measured a CPU
memory-subsystem testbench at 310,000 lines and, applying industry defect rates, expects 3,000 to
6,000 bugs in it; he notes that shipping untested software of that size "would be unthinkable" in
the software industry and is common practice in verification [@sokorac2016testing]. A test that
has quietly stopped testing is one of those bugs, and the one no simulation failure will ever
reveal.

**The end of the test is where nothing is checked.** The research note reads a UVM test as
Meszaros's Four-Phase Test written large, with `build_phase` as fixture setup, `run_phase` as
exercise, the scoreboard and `check_phase` as verify, and `report_phase` as teardown
[@meszaros2007xunit]. That mapping is the research note's own and not Meszaros's. What it exposes
is that the verify slot holds an opinion about the data and nothing about whether the exercise
happened.

Larson answered this in hardware. His tests use the SystemVerilog assertion API from a UVM
testbench to declare which assertions they expect to exercise, and a test that no longer hits them
fails "in much the same manner as when the design is broken" [@larson2014testquality]. The older
software answer is the same move at a smaller scale: the research note records Beck's Assert First
by name alone [@beck2002tdd], and reading that name as this pattern's ancestor, an expectation
written before the thing meant to satisfy it, is this entry's own.

## Structure

Four roles, and the only new class is the first.

The **intent tracker** is one small `uvm_component`. It holds two associative arrays keyed by
string, the declared minimum per name and the observed count per name, a function to declare, a
function to count, and a `check_phase` that raises one `uvm_error` for each name whose count fell
short. It knows nothing about interrupts or scoreboards.

The **declaration site** is the test, at the top of `run_phase` or in `build_phase`, before any
stimulus starts, one declaration per thing the test exists to observe.

The **observation points** are the components that already see those things: the monitor where it
samples and publishes, the scoreboard where it compares. Each calls `hit` with a name.

The **check** is the end of the test. `check_phase` runs after `run_phase`, which makes a count
taken during the run readable as a verdict on it.

```systemverilog
class intent_tracker extends uvm_component;
  `uvm_component_utils(intent_tracker)
  int unsigned want[string]; int unsigned seen[string];
  function void expect_min(string nm, int unsigned n); want[nm] = n; seen[nm] = 0; endfunction
  function void hit(string nm); if (seen.exists(nm) != 0) seen[nm] = seen[nm] + 1; endfunction
  function void check_phase(uvm_phase phase);
    foreach (want[nm])
      if (seen[nm] < want[nm]) `uvm_error("INTENT", {"observed fewer than declared: ", nm})
  endfunction
endclass
```

Two details of that shape matter. `expect_min` creates the `seen` entry and `hit` increments only
an entry that exists, so a counter no test declared records nothing; the tracker measures what was
asked for rather than everything that happened. And the tracker arrives by explicit wiring, a
public handle the parent assigns and the child null-checks in `build_phase`, which is
`cfg-explicit-wiring` applied to one more dependency.

## Worked example

`examples/seq-test-intent-oracle` holds the pair. In `before.sv`, 5 classes in 66 lines, an
interrupt-controller test creates 8 items through `irq_seq`, records the masks it expects to see
raised in `irq_scoreboard.expect_q` and hands each item to `irq_monitor.observe`. The item's mask
constraint has been tightened to the single value `4'h0`, so `observe` never publishes, `write` is
never reached, and the run ends with no `uvm_error` at all. Three SMELL comments mark the
constraint, the starved compare and the test that declares nothing.

`after.sv` applies the four steps in the directory's `README.md` and is 6 classes in 79 lines. The
stimulus, the sequence and the constraint are unchanged, which is the point: the defect is
identical and the verdict is not. `irq_test.run_phase` makes three declarations before calling
`seq.body()`, `expect_min("a_mask_legal", 8)`, `expect_min("irq_raised", 4)` and
`expect_min("sb_compares", 4)`. The monitor hits `a_mask_legal` on every sample and `irq_raised`
where it publishes, and the scoreboard hits `sb_compares` where it compares. The run meets the
first declaration with 8 and misses the other two with 0 against 4, so `check_phase` prints two
`uvm_error` lines that name `irq_raised` and `sb_compares`. The failure says which observation was
missing, not merely that something was.

The stub has no assertion API, so `a_mask_legal` is a named counter standing for the assertion
Larson's form would have declared, and the `README.md` says so.

## Consequences

A test that has stopped testing fails in the regression that runs it rather than in the silicon
that ships without it. This is the gain the pattern exists for, and it is Larson's result
restated: an ineffective test now fails the way a broken design does [@larson2014testquality].

The declarations document the test. A reader asking what a long test is for reads three
declarations at the top of `run_phase` rather than inferring it from the stimulus constraints.
That is a comprehension claim, and comprehension is where the test-smell literature has its
measurements:
Bavota and colleagues measured comprehension about 30 percent better on smell-free tests in a
controlled experiment [@bavota2015testsmells].

The costs are two. The minimums are a second thing to maintain when the stimulus changes, and a
threshold set too high fails a test that is working. The rule this entry offers is to declare the
minimum the test's purpose requires, not the count a typical run produces: a test meant to see an
interrupt raised needs one, and writing 40 because yesterday's run saw 47 buys a false failure the
next time the seed moves. The second cost is that the counters sit in the components, so the test
names an observation another file decides how to count.

## When not to use it

A directed test whose scoreboard already fails on a missing transaction does not need this. If the
checker knows exactly which transaction must arrive and errors when it does not, the oracle is a
second copy of that expectation and will drift from it.

Coverage-driven closure where the functional coverage model is already the statement of intent.
Bins that must be hit are declared, counted and reported by machinery that exists, and a tracker
restating them is duplication.

Very short smoke tests, where the value is in compiling and elaborating rather than observing, and
a declaration is ceremony around a check that nothing crashed.

## Smell it prevents

`seq-test-that-cannot-fail`, Test That Cannot Fail: a test whose only failure path runs through a
component that never receives anything, so it reports success for a run in which nothing happened.
Declaring the observations gives the test a failure path of its own, independent of the
scoreboard's.

## Known uses

Larson's is the one published DV use, and it is the stronger form of this pattern rather than a
weaker one: the declaration names real assertions and the monitoring runs through the
SystemVerilog assertion API [@larson2014testquality]. It is one paper from one company.

Sokorac supplies motivation rather than mechanism. His testbench measurement and the defect count
he extrapolates from it are the reason to expect broken tests in a codebase nobody has tested
[@sokorac2016testing]. Rensch and Johnson name the complementary practice: testing
verification components against the RTL "introduces two variables", so they propose systematic
unit testing of the components with SVUnit [@rensch2016verify]. The two divide cleanly: unit tests
check a component in isolation before the run, an intent oracle checks that the assembled
testbench did something during it.

## SE origin and evidence

The origin is Beck's Assert First, recorded in the research note by name alone [@beck2002tdd], and
the placement is Meszaros's Four-Phase Test, whose verify phase is where a UVM `check_phase` sits
under the note's own mapping [@meszaros2007xunit]. Neither describes counting observations; the
form above is this book's construction.

Evidence tier: **moderate**, and the halves are graded separately. The reason to act is strong.
Test smells impairing comprehension and correlating with defects is item 3 of the ranked list in
the research notes, carried by a controlled experiment [@bavota2015testsmells] and a mining study
finding smelly tests more change- and defect-prone along with the production code they exercise
[@spadini2018testsmells], with the standing caveat about detector validity rather than about the
effect. The smell this pattern fixes is graded on that item.

The prescription is weaker. Larson's paper is one industrial report and no study in these notes
measures declared test intent against an alternative, in hardware or in software. What a reader
can check is in the example: the same defect passes on one side and produces two named failures on
the other, and the mechanism that does it is 12 lines. That is enough for a recommendation and not
for a rule.
