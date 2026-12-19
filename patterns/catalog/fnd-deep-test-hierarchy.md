---
id: fnd-deep-test-hierarchy
kind: smell
name: Deep Test Hierarchy
chapter: 5
layer: foundations
se_principles: [inheritance-depth, fragile-base-class]
fixes: []
fixed_by: [fnd-shallow-hierarchy]
evidence: strong
se_origin: [daly1996depth, prechelt2003depth, mikhajlov1998fragile]
dv_known_uses: [nelson2016patterns, rich2010multiple]
---
## Symptom

Count the `extends` links between `uvm_test` and a test the regression runs. Two is the ceiling
`fnd-shallow-hierarchy` sets, so three or more is the smell, and the two signs below usually travel
with it.

Test names concatenate knobs. `mc_ecc_stress_seed7_test` says ECC, a long run and a seed choice,
and the name is the only place that combination is written down, because no class body holds more
than the last of the three.

Every class in the chain has a `build_phase` whose entire body is `super.build_phase(phase)` and
one assignment. That is the tell: a level spent on a value rather than on structure.

## Why it happens in DV

Subclassing a test is the cheapest edit available. The variant differs by one field, `extends` gives
it the rest, and no reviewer objects to a five-line class. UVM teaches the move: the factory exists
to substitute one type for another, and every component an engineer writes already extends
something.

The regression flow then locks it in. Scripts and coverage databases list tests by class name, so a
variant needs a name to be runnable, and a class is the shortest way to get one. That makes a class
per variant look like a requirement rather than a choice.

SystemVerilog's single inheritance supplies the last push. Rich reported at DVCon in 2010 that
single inheritance leaves classes bloated with unrelated concerns [@rich2010multiple]. Applied to
tests, which is this book's mapping rather than his example, two orthogonal knobs cannot be two
parents, so they become two levels and their order becomes part of the type. Nelson names the
outcome: without composition, teams build "unnecessary and gratuitous class hierarchies"
[@nelson2016patterns].

## Cost

Depth costs maintenance time. Daly and colleagues found three levels of inheritance maintained
faster than a flat design and five levels slower, the non-monotonic shape being the paper's key
result [@daly1996depth]. Prechelt and colleagues re-examined that result and found deeper
hierarchies costlier and the three-level gain not robust [@prechelt2003depth]. They agree that
depth past a few levels costs and disagree about whether shallow beats flat. Neither measured
UVM engineers; reading a five-deep test stack as past that range is this book's mapping.

Depth also travels with faults. Basili and colleagues found depth of inheritance tree among the
Chidamber and Kemerer measures correlating with fault-proneness in student C++ systems
[@basili1996metrics], which supports the direction rather than a number.

The third cost is structural rather than measured. Mikhajlov and Sekerinski formalise why
implementation inheritance breaks subclasses when the base changes [@mikhajlov1998fragile]. The
formalisation gives the mechanism, not how often it fires. A field reset at level two changes every
test below it, and those descendants do not mention the field, so nothing in them points back to
what moved.

## Worked example

`examples/fnd-shallow-hierarchy/before.sv` is the smell in under seventy lines. Six memory
controller test classes sit on five levels, `base_test` through `mc_ecc_stress_seed7_test` in one
chain with `mc_perf_test` as a sibling. Five of the six are runnable variants, and each of those
five has a `build_phase` that is `super.build_phase` plus one assignment. The memory size chosen in
`mc_test` governs the four classes that descend from it. `after.sv` is the fixed form; the
directory's `README.md` narrates the steps.

## Refactoring

Apply `fnd-shallow-hierarchy`, Shallow Test Hierarchy. List every field assigned anywhere along the
chain; in the worked example that is four. Make them the fields of one config object, with the
defaults the chain started from. Collapse the chain to a base test that builds the environment and
one concrete test that fills the config object from a table keyed on a variant string. Move
differences a field cannot express into sequences selected by factory override. Six test classes on
five levels become two on two, and five variants become five rows.

## Detection hint

Two checks and one carve-out, on the Symptom's count. Take each test class's `extends` links up to
`uvm_test`, its depth of inheritance tree less one; three or more is this smell,
flagging four of the six classes in the worked example and none of the fixed version. Then look for
a `build_phase` whose body is a `super.build_phase` call and a single assignment, which a parser
finds and which separates a level spent on a value from one spent on structure. The carve-out
covers both: a subclass that exists only to give a regression flow a name to select, whose body is
empty or sets nothing but the variant string, is not a level of logic and does not count.
