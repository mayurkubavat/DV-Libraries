---
id: fnd-interface-class-role
kind: pattern
name: Interface-Class Role Contract
chapter: 5
layer: foundations
se_principles: [interface-segregation, program-to-interface, role-interface]
fixes: [fnd-bloated-base-class]
fixed_by: []
evidence: contested
se_origin: [martin2002agile, gamma1994]
dv_known_uses: [sokorac2016ifclass, rich2010multiple, goyal2024tlm, doulos_ifclass]
example: examples/fnd-interface-class-role
---
## Intent

Express each capability a component offers as its own interface class, so a client depends on the
one role it needs rather than on a base class carrying every role the bench has.

## Problem and forces

SystemVerilog gives a class one parent. A bench that has to reset everything, dump everything and
clock everything from one place therefore has one obvious home for those three methods: a project
base class every component extends. Rich argued at DVCon in 2010 that this is what single
inheritance does to a class library, leaving classes bloated with unrelated concerns, and that the
Adapter and Wrapper workarounds in OVM's TLM layer buy the missing mechanism back at the cost of
indirection. His proposal, class interfaces, is what IEEE 1800-2012 adopted [@rich2010multiple].
Four forces keep the base growing once it exists.

**Every new capability is a base edit.** The base is the only type all components share, so it is
the only place a call that must reach all of them can go, and one method added there arrives in
every subclass at once.

**Clients receive methods they do not implement.** The default body makes the method legal
everywhere and meaningful in a few places. A subclass that cannot answer it inherits an empty
default or writes an empty override, and the compiler has nothing to say about either.

**The base spends the parent slot.** A component that extends the project base cannot also extend
the UVM class that says what it is. In `before.sv` the driver is not a `uvm_driver#(REQ)` and sits
outside every mechanism that expects one.

**The construct is unfamiliar.** Sokorac reports that interface classes have seen little adoption
in the verification community, because OVM, VMM and UVM all predate SV-2012 and worked around the
missing construct with macros and other design patterns [@sokorac2016ifclass]. That this last force
is what lets the first three survive code review is this book's reading, not a claim Sokorac makes.

## Structure

Three parts. The **role** is an interface class holding the one or few pure virtual methods a
capability needs, and nothing else; this example's three have one each. A SystemVerilog
interface class declares prototypes only: no data members, no default bodies, no constructor. That
restriction keeps a role a contract rather than a second base class.

The **implementer** is a concrete component. It extends whatever class says what it is, usually a
UVM base, and names in its `implements` clause every role it plays and no others. Naming a role
obliges it to define that role's method.

The **role-typed collection** is the client. It declares handles typed as a role, so it can call
only that role's method and can hold any class that implements it, related to the others or not.
The parent injects it, and each component registers itself in `build_phase` after the null check.

```systemverilog
interface class clockable; pure virtual function void tick(); endclass
class pkt_monitor extends uvm_monitor implements resettable, dumpable;
  int unsigned seen;
  virtual function void on_reset(); seen = 0; endfunction
  virtual function string dump(); return $sformatf("seen=%0d", seen); endfunction
  // no tick(): this monitor plays no clock role, and nothing obliges it to
endclass
class tb_registry extends uvm_component;
  resettable r_q[$]; dumpable d_q[$]; clockable c_q[$];
  function void tick_all(); foreach (c_q[i]) c_q[i].tick(); endfunction
endclass
```

## Worked example

`examples/fnd-interface-class-role` holds the pair. In `before.sv` every component extends
`tb_component_base`, which declares `on_reset()`, `dump()` and `tick()` with empty defaults, and
`tb_registry` holds one queue typed as that base. Each of its three loops therefore reaches every
member: `tick_all` calls `tick()` on a monitor with no clock role, and `dump_all` prints the empty
string the driver returns. The three components write out all three methods each, and four of those
nine overrides do nothing.

`after.sv` applies three steps, narrated in the directory's `README.md`. Give each capability its
own interface class, `resettable`, `dumpable` and `clockable`, each with one pure virtual method.
Return each component to the UVM base that says what it is and add an `implements` clause naming
only the roles it plays, which leaves the four empty overrides nowhere to live. Split the registry's
queue into `r_q`, `d_q` and `c_q`, and have each component push itself into its own queues in
`build_phase`, after `super.build_phase` and the null check on the injected registry.

Nine overrides become five, and all five do work. Six classes become three interface classes and
five classes. The driver is a `uvm_driver#(REQ)`, which under the base it could not be.

## Consequences

The registry can no longer make a call a component cannot serve: the queue holding it is typed by
the role it registered for. The empty override disappears as a category, because a class that does
not name a role has nowhere to put one and a class that names a role must define its method or be
rejected. Goyal and Refice re-architected UVM's TLM layer on exactly that property, so that illegal
connections and incomplete implementations fail at compile time rather than at run time
[@goyal2024tlm].

Tool support for the two halves is uneven, as the example records. Verilator 5.052 rejects
`pkt_scoreboard` if it names `clockable` without defining `tick()`, citing the standard, and accepts
pushing a `pkt_monitor` handle into the `clockable` queue, which the assignment rules forbid. This
repository's lint demonstrates the first half only; the second is the standard's requirement alone.

The costs are real. Three interface classes replace one base, so the file holds more named types,
and each role adds a declaration, an `implements` entry and a registration call. Because an
interface class carries no data and no bodies, a capability with shared implementation cannot live
in one: anything common to several `dump()` bodies needs a helper object the implementers hold.
Membership changes character too. Under the base a component was in the registry because of its
type; under roles it is there because its `build_phase` pushed it, so a forgotten push is a
component silently never reset, and the null check does not catch it.

## When not to use it

A bench with a handful of components and a base carrying three methods does not need this. Replacing
that base costs three types, three `implements` clauses and registration code in each component's
`build_phase` to remove four empty bodies. Where the answer is genuinely is-a, inheritance is
correct.

Roles that always travel together should be one role. If every component that can be reset can also
be clocked, `resettable` and `clockable` split a contract nothing splits in practice, and the
registry gains a queue without a distinction. Fold them into one interface class and
separate them when a class appears that plays one and not the other.

The practical limit is tooling. Interface classes are IEEE 1800-2012 constructs, so a simulator,
lint rule set or coding standard that predates that standard or supports it partially makes the
pattern unavailable regardless of its merits. Check the whole flow, not only the simulator.

## Smell it prevents

`fnd-bloated-base-class`, Bloated Base Class: one project base every component extends, carrying a
growing list of virtual methods that most subclasses answer with an empty body, and a client that
calls all of them on all of them. Splitting the base into roles removes the shared list and with it
the empty bodies, because a method a class never names is a method it never stubs.

## Known uses

Sokorac reports four uses of interface classes on an ARM Cortex-A CPU testbench: a subscriber
contract for message passing, pseudo-multiple-inheritance to simplify hierarchies, data
serialization, and object clocking, which the research note records as a small role interface named
`clockable` [@sokorac2016ifclass]. The last names this example's `clockable`, and the same paper
reports the adoption lag.

Rich's 2010 paper is the origin case, made before the construct existed [@rich2010multiple]. Goyal
and Refice give the most recent and most mechanical use: UVM's TLM lacks compile-time checks for
port and interface compatibility and leaks APIs between interfaces, and their re-architecture with
interface classes and mixins makes illegal connections and incomplete implementations compile
errors, released as xvm [@goyal2024tlm].

The Doulos tutorial supplies the decision rule the three papers assume, in its own words: "is-a
implies inheritance; can-do implies interface; has implies aggregation" [@doulos_ifclass]. Roles are
the can-do column.

## SE origin and evidence

The origin is the Interface Segregation Principle, one of the five principles Martin's book treats a
chapter at a time: no client should be forced to depend on methods it does not use
[@martin2002agile]. A component holding a base that declares `tick()` depends on clocking whether or
not it is clocked. The mechanism that makes segregation payable is the older Gang of Four maxim,
program to an interface, not an implementation [@gamma1994]: the registry depends on a method
signature rather than a class.

Evidence tier: **contested**, the grade `cfg-explicit-wiring` and `cfg-abstract-bfm` carry for the
same reason. The ranked evidence list in the research notes bands SOLID as a measurable quality
driver in its contested group, on one positive comprehension experiment, null results on the
dependency injection half in the wild [@yang2008di], an anti-pattern catalog for that half
[@laigner2021di], and the finding that adherence to the principles cannot be operationalised
reliably. No study in that band measures interface segregation specifically, so the grade is
inherited from the family rather than earned.

The neighbouring strong-band result belongs to the smell, not to the pattern. Size dominates
maintenance effort, with smells adding little once size is controlled [@sjoberg2013smells;
@olbrich2010god], which supports shrinking the base but says nothing about interface classes being
the right replacement for it. Composition into a helper object would also shrink it.

Three DV papers converge on this design from different problems, across fourteen years and three
companies: Rich proposing the construct, Sokorac reporting four production uses, and Goyal and
Refice rebuilding a UVM layer with it. That convergence, and the compile-time argument that a role a
class never names is a method it can never be asked for, raise confidence in the practice. Neither
raises the tier, because none of the three measures the outcome.
