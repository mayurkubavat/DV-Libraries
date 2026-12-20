---
id: fnd-shallow-hierarchy
kind: pattern
name: Shallow Test Hierarchy
chapter: 5
layer: foundations
se_principles: [inheritance-depth, composition-over-inheritance, configuration-over-subclassing]
fixes: [fnd-deep-test-hierarchy]
fixed_by: []
evidence: strong
se_origin: [daly1996depth, prechelt2003depth, basili1996metrics, tempero2013inheritance]
dv_known_uses: [nelson2016patterns, edelman2020guidelines, edelman2022polymorphism]
example: examples/fnd-shallow-hierarchy
---
## Intent

Keep the test class hierarchy two levels deep below `uvm_test`, and carry what differs between
tests in a configuration object and a factory override rather than in one class per variant.

## Problem and forces

Subclassing a test costs one line. A variant that needs ECC on extends the test that had it off,
sets one field, and is done; the next variant extends that one. Nothing in the flow objects, and
after a year the stack is `base_test`, a chip test, a block test, a feature test and a variant
test, each adding a `build_phase` that calls `super.build_phase` and assigns one field. Four forces
turn that convenience into a maintenance problem.

**Each level hides a decision.** A test's real configuration is the union of the assignments along
its chain, and no single file holds it. In `before.sv` the deepest test's own body sets one knob and
inherits three more from three ancestors, so reading what it runs means reading four other classes.

**A change at one level reaches every descendant.** Mikhajlov and Sekerinski formalise why
implementation inheritance breaks subclasses when the base changes [@mikhajlov1998fragile]. The
memory size chosen at level two in `before.sv` reaches the four classes that descend from it, and
none of those four mentions memory size, so the coupling is invisible from the code it governs.

**Depth costs past two or three levels.** Two controlled experiments measured it and disagree in
detail. Daly and colleagues found three levels of inheritance maintained faster than a flat design
and five levels slower, and the non-monotonic shape is the paper's key result [@daly1996depth].
Prechelt and colleagues re-examined that result and found deeper hierarchies cost more maintenance
time, with the three-level gain not robust [@prechelt2003depth]. What survives both is the upper
half: depth past a few levels costs, and whether a shallow hierarchy is faster than flat is not
settled. Reading a five-deep UVM test stack as past that range is this book's mapping. Neither
experiment measured SystemVerilog, UVM or verification engineers.

**Inheritance here is doing reuse, not customization.** Tempero and colleagues examined 93
open-source Java systems and more than 200,000 types and found inheritance used heavily for
subtyping and reuse and far less for customizing behaviour [@tempero2013inheritance]. A test that
extends its parent to inherit a built environment and then assigns a field is that use exactly. It
is a weak reason to spend a level: a configuration object supplies the same reuse with one class
instead of one per variant.

## Structure

Four roles. The **base test** extends `uvm_test`, builds the environment and knows nothing about
variants. The **concrete test** extends the base test and is the only runnable test class. The
**config object** extends `uvm_object` and holds one field per knob that varies, with defaults. The
**variant table** lives in the concrete test's `build_phase`: a `case` on a variant string, one arm
per variant, each arm assigning the fields that variant changes. The concrete test then passes the
config object down through `uvm_config_db`, which works because a component's `build_phase`
completes before its children's run.

```systemverilog
class mc_test extends base_test;
  mc_test_cfg cfg;
  string      variant;
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    cfg = mc_test_cfg::type_id::create("cfg");
    if (!uvm_config_db#(string)::get(this, "", "VARIANT", variant))
      `uvm_fatal("MC", "no VARIANT string set for mc_test")
    case (variant)
      "mc_ecc": cfg.ecc_en = 1'b1;
      default:  `uvm_fatal("MC", "unknown variant string")
    endcase
    uvm_config_db#(mc_test_cfg)::set(this, "env", "cfg", cfg);
  endfunction
endclass
```

A fifth role is not a class in the test hierarchy at all. Differences a field cannot express, a
different traffic mix rather than a different length, belong to a sequence, and one
`set_type_override_by_type` call substitutes the variant sequence for the base one. That keeps
behavioural variation off the test stack entirely.

## Worked example

`examples/fnd-shallow-hierarchy` holds the pair. `before.sv` builds a memory-controller test stack
by subclassing: `base_test` builds the environment, `mc_test` sets the memory size, `mc_ecc_test`
enables ECC, `mc_ecc_stress_test` lengthens the run and `mc_ecc_stress_seed7_test` fixes a seed
knob, with `mc_perf_test` hanging off `mc_test` as a sibling. Five `extends` links separate
`uvm_test` from the deepest test. Six test classes exist and five of them are runnable variants.

`after.sv` applies four steps, narrated in the directory's `README.md`. List every field the chain
sets, which is four. Make them a config object, `mc_test_cfg`, carrying its own defaults. Collapse
the chain to `base_test` plus one concrete `mc_test`, which reads a variant string and fills the
config object from a `case` table before handing it to the environment. Move behaviour that no field
expresses into a sequence: `mc_stress_seq` extends `mc_seq` and replaces it by factory override.

Six test classes on five levels become two test classes on two levels, and the five runnable
variants become the five rows of one `case` statement. The stub has no factory override
API and its `get_type()` returns null, so `after.sv` names the
`set_type_override_by_type(mc_seq::get_type(), mc_stress_seq::get_type())` call in a comment and
demonstrates the variant mechanism through the table, which is the half that compiles.

## Consequences

A variant becomes a row. Adding one is an edit inside a single `case` statement rather than a new
file and a new class name, and the whole variation space is readable in one screen instead of
assembled by following `extends` links. A knob that changes
meaning changes in one declaration. The factory also sees one test type however the run was
configured, so an override on the test applies to every variant at once.

The costs are real. The table grows with the variants, and a long `case` is its own thing to read,
though a flat list of one-line arms scans more easily than the same information spread over five
classes. The variant string is checked at run time, not at elaboration. `after.sv` fails on both of
the ways it can go wrong, a key that was never set and a value no arm matches, with a `uvm_fatal`
on the `config_db` lookup and another on the `default` arm. Both fire in simulation, where a
misspelled class name would have failed at compilation. That is the cost `cfg-stringly-config`
names, accepted here for one string at one boundary. And a variant that needs different structure
rather than different values, a second environment topology, still needs a class. That class is the
legitimate third level, and this pattern's rule is that such a level is spent on structure and
never on a field assignment.

## When not to use it

A project with three tests does not need it. One base and two concrete tests are already shallow,
and a config object, a variant string and a table is machinery bought against growth that may not
come.

A variant that changes the environment's structure is the second exclusion. If the difference is a
second agent, a different scoreboard or a different connection topology, the difference is not a
knob, and forcing it into one produces a `build_phase` full of conditionals in place of the subclass
that would have said it plainly.

The third case is a regression flow that selects tests by class name and cannot pass a variant
string. Plenty of flows are built that way, and the pattern has nothing to offer them directly. The
workaround is a thin subclass per variant whose whole body sets the variant string, which restores
the names the flow needs while keeping every decision in the table. The logic is still two levels
deep even though the type is three, and `fnd-deep-test-hierarchy` carves that case out of its
detection hint.

## Smell it prevents

`fnd-deep-test-hierarchy`, Deep Test Hierarchy: a chain of test classes each contributing one field,
where the configuration a test runs under is the union of its ancestors and the name is the only
place the combination is written down. Moving those fields into a config object removes the reason
each level existed.

## Known uses

No DV paper surveyed states the two-level rule as a pattern, which is why the entry argues it
rather than reporting it. Three sources support the parts. Nelson names the failure mode:
without composition, teams build "unnecessary and gratuitous class hierarchies"
[@nelson2016patterns]. Edelman and Spear's guideline set includes grouping values into config
objects rather than individual `config_db` entries, creating through the factory anything you may
override, and giving sequences user-defined virtual methods with arguments, which are the three
mechanisms this pattern uses to empty the hierarchy [@edelman2020guidelines]. The one scalar
`after.sv` still fetches, the variant string, is the single boundary lookup that
`cfg-explicit-wiring`, Explicit Dependency Wiring, allows; every other value reaches the
environment inside the config object. Edelman's 2022 paper
shows the result in practice: new transactions and sequences added to an existing testbench purely
by factory overrides and virtual methods, "not changing any existing code"
[@edelman2022polymorphism].

## SE origin and evidence

The SE origin is the inheritance-depth literature rather than a named pattern. Daly and colleagues
ran the first controlled experiment on maintaining hierarchies of different depths
[@daly1996depth]; Prechelt and colleagues re-examined it [@prechelt2003depth]; Basili and
colleagues' validation of the Chidamber and Kemerer metrics found depth of inheritance tree among
the measures correlating with fault-proneness, in student C++ systems [@basili1996metrics]; Tempero
and colleagues characterise what inheritance is actually used for [@tempero2013inheritance].

Evidence tier: **strong**, on item 4 of the ranked list in the research notes: deep inheritance
hierarchies raise maintenance cost beyond two or three levels, with composition over inheritance the
supported response. Two caveats belong with that grade. The depth result is not monotonic in the
first experiment, where three levels beat a flat design and five lost to it [@daly1996depth], and
the replication found that gain not robust [@prechelt2003depth], so the supported claim is that
depth past a few levels costs, not that shallower is always better. The fault-proneness correlation
is from student systems and is a correlation [@basili1996metrics]. What is not measured anywhere is
this pattern's replacement, a config table against a class chain.
