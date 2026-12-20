---
id: cfg-config-object
kind: pattern
name: Config Object per Agent
chapter: 6
layer: configuration
se_principles: [data-clump, primitive-obsession, encapsulation]
fixes: [cfg-stringly-config, cfg-service-locator]
fixed_by: []
evidence: strong
se_origin: [fowler2018refactoring, gamma1994]
dv_known_uses: [spear2020cfgdb, edelman2020guidelines, aynsley2014easier, lowrisc_dvstyle]
example: examples/cfg-config-object
---
## Intent

Group every knob an agent needs into one object that travels as a single handle, so the agent's
configuration has a type, a default, and one place to read it.

## Problem and forces

Knobs multiply per protocol. A bus agent starts with an active/passive flag and acquires an
outstanding-transaction limit, a pipelining mode, an idle-cycle count and a protocol-checking
switch before the first regression. Each one arrives as a separate `uvm_config_db`
entry because that is the cheapest edit at the moment it is needed. Four forces make that cheap
edit the wrong one.

**Lookup cost grows with entry count.** A `set` published on the scope `"*"` matches every
component beneath the setter, and every `get` in the hierarchy then walks the stored entries
matching its own path against those wildcards. Spear reports up to ten times fewer entries for the
same testbench when values are grouped into config objects [@spear2020cfgdb]. Ten times fewer
entries is ten times fewer regex comparisons per
lookup, once per key per component during `build_phase`.

**A missing string is a silent default.** The database is keyed by a string no compiler checks. A typo in the `set` or the `get`, or a scope that does not match the component's path,
produces a `get` that returns zero and leaves the target at its initial value. If the caller does
not test the return value, the run continues with a plausible wrong number. Easier UVM makes
checking that return value an explicit rule for this reason [@aynsley2014easier].

**There is no single place to read the agent's contract.** With scalars, everything an agent can be
told is spread across the `build_phase` bodies of the driver, the monitor and the agent itself. A
new engineer learns the contract by grepping, and a reviewer cannot tell whether a `set` in a test
has a matching `get` anywhere.

**Duplication follows.** Two components needing the same knob each write their own `get`, so the
value is looked up twice and can be spelled differently in each.

Edelman and Hansen document `uvm_config_db` lookup, precedence and first-wins rules
[@edelman2016cfg]. Cooper and Marriott explain its relationship to the resource database and the
confusion it causes newcomers [@cooper2014cfgdb]. A third is its missing manual [@glasser2014cfg].
A fourth argues that engineers should reach past it for the `uvm_resource_db` API underneath
[@cummings2023resources]. Four papers over nine years on one configuration API is itself evidence
that the raw API is a hotspot, not a neutral mechanism.

## Structure

One `uvm_object` subclass per agent holds its configuration. Every field carries the default the
agent should use when a test says nothing, so the object is usable as soon as it is constructed.
The agent owns one handle to it. Each child that reads configuration holds a handle to the same
object, assigned by the agent immediately after `create`, before the child's own `build_phase`
runs.

```systemverilog
class bus_agent_cfg extends uvm_object;
  `uvm_object_utils(bus_agent_cfg)
  uvm_active_passive_enum is_active = UVM_ACTIVE;
  int unsigned max_outstanding = 8;
  bit          pipelined       = 1;
  function new(string name = "bus_agent_cfg"); super.new(name); endfunction
endclass
```

The environment constructs the object, adjusts the fields it cares about, and publishes it at the
agent's exact instance path. The agent performs one `get` and treats its absence as fatal.
Configuration then flows downward by handle assignment, ordinary SystemVerilog with
compile-time type checking, not through the database.

## Worked example

`examples/cfg-config-object` holds the pair. In `before.sv` the environment publishes five scalar
entries on the scope `"*"`, and driver, monitor and agent issue seven `get` calls between them.
Two keys, `max_outstanding` and `pipelined`, are read by two components each, and the readers of
`pipelined` handle a missing key differently. The driver tests the `get` and assigns zero on
failure; the monitor discards the return value, so its `pipelined` keeps its initializer of one.
Misspell the `set` scope and the two components drive and check the same bus in different modes,
silently.

`after.sv` applies three steps, narrated in the example's `README.md`. Introduce `bus_agent_cfg`
with the defaults the environment was publishing. Replace the scalar `get` calls with one object
`get` in the agent, followed by handle assignment to `mon.cfg` and `drv.cfg`. Replace the wildcard
`set` calls with one `set` at scope `"agt"`. Five sets and seven gets become
one set and one get, and the driver and monitor no longer name the database.

## Consequences

The agent costs one database lookup instead of one per knob per component, and nothing below it
participates in wildcard matching. Defaults live with the type, so a test wanting stock behaviour
writes nothing. Adding a
knob touches one class rather than one `set` site and every `get` site. Fields are typed, so a
misspelled name is a compile error rather than a silent default. Debugging improves because
an agent's whole configuration prints from one handle.

The costs are real. Each agent gains a class to place in a package and keep in step. The object is also a natural dumping ground: adding a field is easy, and a config
object that has grown a scoreboard's thresholds and a test's iteration count is the
global bag in typed form. The `cfg-typed-config` entry covers the validation and construction
discipline that keeps the object honest as it grows.

## When not to use it

A passive monitor in a throwaway block bench with one knob does not need an object. The
scalar `get` is one line, the class is fifteen, and the bench dies before the second knob arrives.

A knob that must differ per instance below the agent is the harder case. One config object handed
to two drivers gives both the same value by construction, which is usually the point but is wrong
when the instances are deliberately asymmetric. The answer is a nested config object per
sub-instance, not a scalar `set` slipped back in beside it, because that scalar reintroduces the
wildcard matching the pattern removed.

A value that changes during the run is not configuration. Fields written after `build_phase`, such
as a running transaction count or an arbitration winner, are run-time state that happens to be
reachable from a widely shared handle. Putting them in the config object makes every holder of
the handle a writer, with no record of who wrote last. The `cfg-mutable-after-build`
entry covers that failure and where the state belongs instead.

## Smell it prevents

`cfg-stringly-config`, Stringly-Typed Configuration: scalar `set` and `get` pairs keyed by string,
published on wildcard scopes and pulled independently by each component that needs them.

It also reduces `cfg-service-locator`, Service Locator Everywhere: one object cuts an agent's
lookups from one per scalar to one per agent.

## Known uses

Edelman and Spear list grouping values into config objects rather than individual `config_db`
entries among the thirteen numbered recommendations of their guideline paper
[@edelman2020guidelines]. Easier UVM devotes one of its eighteen categories to configuration and
requires every `config_db::get` return value to be checked [@aynsley2014easier].
The lowRISC DV coding style guide, the one open-source and project-enforced example, names config
objects in its comportable style and requires `uvm_config_db` over
`uvm_resource_db` [@lowrisc_dvstyle]. Spear's configuration-database guidelines, the source of the
entry-count figure above, add that wildcards belong at the end of a scope string rather than as the
whole of it [@spear2020cfgdb].

## SE origin and evidence

The software-engineering name for the starting condition is a Data Clump: the same values
travelling together through many signatures, with Primitive Obsession and Long Parameter List
alongside it in Fowler's catalog [@fowler2018refactoring]. The prescribed refactorings,
Introduce Parameter Object and Preserve Whole Object, are the move this pattern makes in UVM
terms. Underneath is the Gang of Four maxim favouring object composition over class inheritance
[@gamma1994]. An agent holding a config object absorbs a new mode by setting a field. An agent
configured by subclassing needs a new class per combination.

Evidence tier: **strong**, on the smell side rather than the pattern side. Khomh and colleagues
measured smelly classes as more change-prone across releases of two large systems
[@khomh2009smells]. The research notes rank change- and fault-proneness together as the
best-supported smell finding, drawing also on Palomba and colleagues' large-scale study of
change- and fault-proneness at scale [@palomba2018smells] and on Tufano and colleagues' finding
that smells are introduced at creation and rarely removed [@tufano2017smells].
The qualification is that the effect is smaller than folklore once size is controlled for
[@sjoberg2013smells]. The DV cost claims are practitioner reports, not controlled experiments, and
the general proposition that design patterns improve maintainability is contested in the SE
literature. The narrower claim made here is the supported one.
