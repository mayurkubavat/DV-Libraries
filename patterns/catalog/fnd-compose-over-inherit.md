---
id: fnd-compose-over-inherit
kind: pattern
name: Composition over Inheritance
chapter: 5
layer: foundations
se_principles: [composition-over-inheritance, fragile-base-class, duplicated-code]
fixes: [fnd-clipboard-inheritance]
fixed_by: []
evidence: strong
se_origin: [gamma1994, mikhajlov1998fragile, juergens2009clones]
dv_known_uses: [nelson2016patterns, timi2020composition, zicha2017sequences]
example: examples/fnd-compose-over-inherit
---
## Intent

Give a component new behaviour by composing objects it holds, not by subclassing it, so that a
combination of behaviours is a list assembled at build time rather than a class written at compile
time.

## Problem and forces

SystemVerilog has single inheritance. A class names one parent, so a class needing two independent
behaviours cannot inherit both. Rich showed at DVCon in 2010 that this leaves classes bloated with
unrelated concerns, and that the Adapter and Wrapper workarounds in OVM's TLM layer buy the missing
mechanism back at the cost of indirection [@rich2010multiple]. Four forces turn the language limit
into a maintenance problem.

**Combinations multiply as types.** Covering every subset of independent behaviours by subclassing
costs two classes for one behaviour, four for two and eight for three. Nelson states the DV
consequence: without composition, teams build "unnecessary and gratuitous class hierarchies"
[@nelson2016patterns].

**The copies drift.** A class that can inherit only one of two behaviours acquires the other by
copy, which is Duplicated Code in Fowler's catalog [@fowler2018refactoring]. Juergens and colleagues
found inconsistent changes to clones frequent, and a measurable share of them faults
[@juergens2009clones]. The DV form, this book's mapping rather than a result that paper reports, is
a bug fixed in one driver copy and left in the sibling cloned from it.

**A base-class change reaches every subclass.** Mikhajlov and Sekerinski formalise why
implementation inheritance breaks subclasses when the base changes [@mikhajlov1998fragile]. With
four subclasses over one driver, every edit to the base method is an edit to four behaviours at
once, and the compiler reports nothing.

**Depth itself costs.** Two controlled experiments on inheritance depth agree that maintenance cost
rises past a few levels, and disagree about whether shallow hierarchies help [@daly1996depth;
@prechelt2003depth].

UVM's own style pushes against all four. Every component an engineer writes already extends
something, the factory exists to substitute one subclass for another, and the usual training path
teaches `extends` long before it teaches holding an object. A fifth subclass looks like house style.
That reading is this book's inference, not a claim any cited source makes.

## Structure

Four roles. The **policy interface** is an abstract base declaring the single operation the host
will call and nothing else. The **concrete policies** are one class per behaviour, each holding
whatever state that behaviour needs. The **host component** holds a collection of handles typed as
the abstract base and iterates over it, naming no concrete policy. The **composer**, an environment
or a test, builds the subset it wants and pushes it into the host before the host's `build_phase`
runs.

```systemverilog
virtual class pkt_policy extends uvm_object;
  function new(string name = "pkt_policy"); super.new(name); endfunction
  pure virtual task apply(ref pkt_item it);
endclass
class pkt_driver extends uvm_driver#(pkt_item);
  `uvm_component_utils(pkt_driver)
  pkt_policy policies[$];
  virtual task drive(pkt_item it);
    foreach (policies[i]) policies[i].apply(it);
  endtask
endclass
```

This is the Strategy pattern with the host holding several strategies instead of one. The abstract
base carries no factory registration: `uvm_object_utils` generates a `create` that constructs the
registered type, and an abstract class cannot be constructed, so registration belongs on the
concrete policies. Where the policies must also inherit from somewhere else, the SystemVerilog
1800-2012 interface class replaces the virtual class, which is the mechanism Nelson's Strategy
example uses [@nelson2016patterns].

## Worked example

`examples/fnd-compose-over-inherit` holds the pair. In `before.sv` a packet driver needs rate
limiting and error injection. `pkt_driver_rate` and `pkt_driver_err` each extend `pkt_driver`, and
`pkt_driver_rate_err` extends `pkt_driver_rate` and copies the error-injection body out of
`pkt_driver_err` because it cannot extend both. Four driver classes for two behaviours, and the
file's closing comment names the four more that logging would need, for eight.

The clone has already drifted. `pkt_driver_err::drive` increments its counter before testing it, so
packet zero is clean. The copy in `pkt_driver_rate_err::drive` tests before it increments and still
corrupts packet zero. The two classes disagree about which packets carry an injected error, and no
compiler or lint rule sees it.

`after.sv` applies three steps, narrated in the directory's `README.md`. Extract the varying
behaviour into `virtual class pkt_policy` with `pure virtual task apply(ref pkt_item it)`. Move each
copied body into one policy class, `rate_policy`, `err_policy` and `log_policy`, so the error rule
exists once and in its fixed form. Make `pkt_driver` hold `pkt_policy policies[$]`, null-check each
entry at the top of `build_phase`, and apply them in list order through the abstract base. Four
driver classes become one driver, one abstract base and three policies, and the environment selects
a combination with `push_back` instead of by naming a class.

## Consequences

A combination stops being a type. Five driver-side classes in `after.sv` cover all eight subsets of
three behaviours, and a fourth behaviour costs one more policy rather than doubling a hierarchy.
Each policy is testable alone, since it has one method, its own state and no component around it, so
a unit test constructs it and calls `apply`. A behaviour buried in a driver subclass cannot be
exercised without building the driver. The hierarchy also stays shallow, one level below the UVM
base, short of the depths at which the two experiments located their cost [@daly1996depth;
@prechelt2003depth].

The costs are real. Each transaction pays one virtual call per policy, which matters only in the
innermost driver loops. Policy order is part of the behaviour and invisible in any type. Two
policies that both write the same item field give the last one the final say, so the order belongs
in the host's documented contract, not only in whichever environment happens to push them.
Composition also moves a class of error from compile time to run time. A wrong subclass is a type
error, while a wrong policy list is a testbench that builds, runs and verifies the wrong thing. The
null check in `build_phase` catches only the crudest form of that. Debugging shifts too, since a
trace through a policy list names `apply` rather than a class.

## When not to use it

A component with exactly one variant that will not change should stay one class. The Doulos rule of
thumb is the short form: is-a implies inheritance, can-do implies an interface class, has implies
aggregation [@doulos_ifclass]. A policy base plus one policy is three classes doing one class's
work, which is Fowler's Speculative Generality [@fowler2018refactoring].

Behaviour that must change what the component is, rather than what it does, is not a policy. A
driver for a different transaction type is a different `uvm_driver#(REQ)` parameterization, not the
same driver with a policy attached. The moment a proposed policy would change the host's own
contract, the extension mechanism is the wrong one.

When a factory override of a single subclass is the whole customization need, use the factory. If a
test substitutes one class and will never ask for a combination, `set_type_override` does the job
with no new abstraction. The pattern earns its cost at the second combination, not the first
variant.

## Smell it prevents

`fnd-clipboard-inheritance`, Clipboard Inheritance: sibling subclasses whose method bodies are
copies of each other, written that way because single inheritance cannot combine the behaviours they
carry, with a later fix applied to one copy and not the rest. Moving each body into its own policy
leaves exactly one copy to fix.

## Known uses

Nelson ports design-pattern examples to SystemVerilog 1800-2012, implementing Strategy through
interface classes and `implements`, porting Decorator among others, and arguing that composition was
impractical before that standard and that its absence produces gratuitous hierarchies
[@nelson2016patterns]. Timi reaches the same structure from constraints: mixin-based constraint
layering suffers name collisions, unreadable chains and type explosion, and his replacement is
constraint policy objects composed into the instance [@timi2020composition]. The mixin idiom is the
one his 2014 post documents [@timi2014mixins]. Reading the pair as one author reversing a position
is this book's inference. Zicha and Combes add rate control to packet sequences without modifying
them, "prioritizing composition rather than strict inheritance", though by way of mixins and the
Visitor pattern rather than a policy list [@zicha2017sequences]. Their problem is the one the
example's `rate_policy` solves. Timi names the failure mode directly in an earlier post, where
protocol variants force "clipboard-based inheritance" and the fix is an abstract proxy the driver
talks to [@timi2015ifpoly].

## SE origin and evidence

The maxim is the Gang of Four's, stated on page 20 of the catalog: favor object composition over
class inheritance [@gamma1994]. Its theoretical backing is the fragile base class problem, which
formalises why implementation inheritance couples a subclass to decisions the base is free to change
[@mikhajlov1998fragile].

Evidence tier: **strong**, resting on two items of the ranked list in the research notes rather than
on the pattern's popularity. First, duplicated code causes faults when clones are changed
inconsistently [@juergens2009clones], which is how the smell this pattern fixes produces bugs.
Second, deep inheritance hierarchies raise maintenance cost past two or three levels
[@daly1996depth; @prechelt2003depth], with composition named as the supported response [@gamma1994;
@mikhajlov1998fragile].

Three qualifications belong with that grade. Kapser and Godfrey's catalog of cloning patterns shows
that much cloning is reasonable engineering: forking a copy for a variant expected to diverge is
legitimate, and verbatim or parameterized snippets kept in parallel are the harmful kinds
[@kapser2008cloning]. So an agent copied to fork a protocol variant that will genuinely diverge is
not this smell, while a combination class that copies a sibling's body and is expected to stay in
step with it is. Next, what survives both depth experiments is that depth past a few levels costs,
not that shallow design is free [@daly1996depth; @prechelt2003depth]. Last, the DV known uses are
practitioner papers and blog posts rather than controlled experiments, and the proposition that
design patterns improve maintainability is contested in the SE literature. The narrow claim graded
strong here is the supported one: copies that must stay in step do not, and the fault arrives with
the change that reaches only one of them.
