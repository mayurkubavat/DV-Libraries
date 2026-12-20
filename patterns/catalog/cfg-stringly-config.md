---
id: cfg-stringly-config
kind: smell
name: Stringly-Typed Configuration
chapter: 6
layer: configuration
se_principles: [primitive-obsession, global-data]
fixes: []
fixed_by: [cfg-config-object]
evidence: strong
se_origin: [fowler2018refactoring]
dv_known_uses: [spear2020cfgdb, edelman2016cfg, cooper2014cfgdb]
---
## Symptom

A component's `build_phase` is a run of `uvm_config_db#(T)::get` calls, one per knob, each keyed by
a string literal. The matching `set` calls sit in an environment or a test and use `"*"` as the
scope, so the value is offered to every component below the setter rather than the one that needs
it. Several `get` calls are not tested for success, so an absent key leaves the variable at its
declaration value. The same key is often fetched by two sibling components, each
with its own fallback. Nothing in the source states what the agent as a whole can be told.

This is two of Fowler's smells at once [@fowler2018refactoring]: Primitive Obsession, because bare
scalars and string literals stand in for the agent-configuration type nobody declared, and Global
Data, because the database is one store that any component can write and any can read.

## Why it happens in DV

`uvm_config_db` is the first configuration mechanism every UVM tutorial teaches, usually with a
virtual interface and a single scalar, and that example generalises badly to the tenth knob. A
scalar needs no new class, no package placement and no factory registration, so it is the smallest
edit available when a knob is required under schedule pressure. Wildcards compound this because
they appear to work, and their cost stays invisible until the testbench is large. The API's own
complexity then discourages cleanup: engineers who do not understand the precedence and first-wins
rules are reluctant to touch a `set` that currently gives the right answer.

## Cost

Every wildcard `set` turns every `get` in the subtree into a regex match against the stored
entries. Spear reports up to ten times fewer database entries when values are grouped into config
objects, with that matching cost as the reason to care [@spear2020cfgdb]. The debug cost is
documented rather than measured. Edelman and Hansen describe `uvm_config_db` as a complex machine
used by every SystemVerilog UVM testbench that is hard to debug, and propose trace output as the
remedy [@edelman2016cfg]. Cooper and Marriott wrote a DVCon paper to demystify the database, a
fair indication of how much explanation it needs before it can be used correctly
[@cooper2014cfgdb].

The correctness cost is the one that reaches schedules. An unchecked `get` that misses does not
fail. It leaves a default in place and the run proceeds, so the testbench exercises a configuration
nobody chose and coverage is credited to a mode that was never driven. Two components reading the
same key with different fallbacks disagree silently.

## Worked example

`examples/cfg-config-object/before.sv` is the smell in fifty-three lines. One environment publishes five
scalars on the scope `"*"`; the driver, monitor and agent issue seven `get` calls between them;
two of the keys are read twice; and when `pipelined` is missing the driver falls back to zero while
the monitor keeps its initializer of one.
`after.sv` is the fixed form and the directory's `README.md` narrates the steps.

## Refactoring

Apply `cfg-config-object`, Config Object per Agent, in three steps. Introduce a `uvm_object`
subclass holding every knob the agent and its children read, each field carrying the default the
environment published. Replace the scalar `get` calls with one object `get` in the agent, treat its
absence as fatal, and assign the handle to each child immediately after `create` so the child reads
fields instead of the database. Replace the wildcard `set` calls with one `set` at the agent's
exact instance path. This takes the worked example from five sets and seven gets to one set and one
get.

## Detection hint

Two counts flag this without semantic analysis. Count `uvm_config_db#(T)::set` calls whose scope
argument begins with `"*"` and whose `T` is a scalar rather than a class handle. Count components
whose `build_phase` holds more than two `uvm_config_db::get` calls. Either count is worth a look on
its own; both in one agent is the smell. A third signal, for review rather than a script, is any
`get` whose return value is discarded through `void'(...)`, which turns a missing key into a silent
default.
