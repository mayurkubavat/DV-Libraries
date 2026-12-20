---
id: fnd-bloated-base-class
kind: smell
name: Bloated Base Class
chapter: 5
layer: foundations
se_principles: [large-class, the-blob, interface-segregation]
fixes: []
fixed_by: [fnd-interface-class-role]
evidence: strong
se_origin: [fowler2018refactoring, brown1998antipatterns, olbrich2010god, sjoberg2013smells]
dv_known_uses: [rich2010multiple, sokorac2016ifclass]
---
## Symptom

One class sits under every component in the project, usually called something like
`tb_component_base`, and it grows. Its list of virtual methods records the history of the bench: a
reset hook, a dump, a per-cycle tick. Each arrived because somebody needed to call it on everything.

The second signal is in the subclasses. Most answer most of those methods with an empty body, by
inheriting the base's empty default or by writing the override out and leaving it blank.

The third is the caller. A registry holds a queue typed as the base and calls each method on every
member, so a monitor with no clock is ticked and a scoreboard with nothing to print is dumped.

## Why it happens in DV

A single base is the shortest path from "this call has to reach everything" to working code. The
alternative needs a construct SystemVerilog only acquired in 2012; the base needs one edit.

UVM supplies the shape. Every component already extends `uvm_component`, itself a long list of
virtual methods with empty defaults, so a project base doing the same one level down reads as house
style rather than as a decision. That reading of UVM's influence is this book's, not a claim the
cited papers make. The replacement is also unfamiliar: Sokorac reports that interface classes have
seen little adoption in the verification community, because OVM, VMM and UVM all predate SV-2012 and
worked around the missing construct with macros and other design patterns [@sokorac2016ifclass].

And the base is never wrong on the day it grows. A method with an empty default breaks nothing and
compiles everywhere, so each increment passes review on its own merits. The cost is visible only in
the accumulation.

## Cost

The base is a Large Class in Fowler's catalog and The Blob in the AntiPatterns catalog: one class
that has absorbed responsibilities belonging to several [@fowler2018refactoring;
@brown1998antipatterns]. Rich's word for what single inheritance does to such a library is
"bloated" with unrelated concerns, in the DVCon 2010 paper that proposed class interfaces as the fix
[@rich2010multiple].

The measured costs are size costs. God classes change more often and carry more defects in absolute
terms than ordinary classes, though fewer per line of code, so part of the harm is size rather than
the smell [@olbrich2010god]. Smell effects on maintenance effort were small once file size was
controlled across four equivalent systems, whose authors recommended limiting size rather than
chasing smells [@sjoberg2013smells]. Both point the same way: break the base up because it is large
and every component depends on all of it.

Two costs are specific to DV and are this book's reading rather than published measurements. The
base consumes the one parent slot the language allows, so a component extending it cannot extend the
UVM class that says what it is, and an empty override is indistinguishable from an unfinished one.

## Worked example

`examples/fnd-interface-class-role/before.sv` is the smell in seventy-two lines.
`tb_component_base` declares `on_reset()`, `dump()` and `tick()`, each with an empty default. Three
components extend it and write out all three methods each, and four of those nine overrides do
nothing. `tb_registry` holds one queue typed as the base, so all three of its loops reach all three
members. `after.sv` is the fixed form and the directory's `README.md` narrates the steps.

## Refactoring

Apply `fnd-interface-class-role`, Interface-Class Role Contract, in four steps. List the roles the
base carries, one per capability some subclass implements and others stub. Declare an interface
class for each, holding that capability's pure virtual methods and nothing else. Move each component
back to its UVM base and add an `implements` clause naming only the roles it plays, which leaves
every empty override nowhere to live. Split the caller's base-typed collection into one per role,
with each component registering itself for its own roles. The old base is then empty and goes too.

## Detection hint

Two counts find this mechanically. First, for each subclass, the fraction of the base's virtual
methods it overrides with a non-empty body; a base whose subclasses average below half is carrying
roles that do not belong together. Second, the number of overrides whose body is empty or a bare
`return`, which a parser over class bodies finds without understanding UVM. Both move the wrong way
with every method the base acquires, so watch the direction rather than a threshold. For review
rather than a script, find the collection typed as the project base and ask what its loops call.
