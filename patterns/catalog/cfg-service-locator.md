---
id: cfg-service-locator
kind: smell
name: Service Locator Everywhere
chapter: 6
layer: configuration
se_principles: [global-data, hidden-dependencies]
fixes: []
fixed_by: [cfg-explicit-wiring, cfg-config-object]
evidence: moderate
se_origin: [fowler2004di, laigner2021di]
dv_known_uses: [edelman2016cfg, cooper2014cfgdb, glasser2014cfg]
---
## Symptom

`uvm_config_db#(T)::get` appears in leaf components: drivers, monitors, sequencers, anything that
constructs no children. The matching `set` calls sit in a test and use `"*"` as the scope, so one
publication reaches every component in the subtree. The same key is fetched at two or three levels
of one hierarchy, by the environment, each agent and each driver, and each caller decides for
itself what a missing key means.

The software-engineering name for the shape is Service Locator, which Fowler defines as the
alternative to Dependency Injection: the component asks a registry for what it needs instead of
being handed it by an assembler [@fowler2004di]. The consequence is a hidden dependency. Reaching a
collaborator through a global rather than declaring it is among the twelve dependency injection
anti-patterns catalogued by Laigner and colleagues, where poor injection raises coupling instead of
lowering it [@laigner2021di]. Here the global is the configuration database.

## Why it happens in DV

Every UVM tutorial opens with `uvm_config_db`, usually setting a virtual interface from the top
module and getting it in the driver. That example is correct and generalises badly: the one case
where the locator is unavoidable, crossing from a module into the class hierarchy, is presented as
the normal way components obtain anything. For a bench with one agent it costs nothing visible.

The factory pushes in the same direction. `type_id::create` lets any component be constructed and
overridden from anywhere, so "create anywhere, configure from anywhere" reads as the methodology's
own idiom rather than a shortcut. A `get` is also one line, while wiring a handle through a parent
changes two files.

## Cost

The debug cost is documented rather than measured. Edelman and Hansen call `uvm_config_db` a
complex machine used by every SystemVerilog UVM testbench that is hard to debug and complex to
understand, and explain how its lookup, precedence and first-wins against last-wins rules differ
between UVM 1.1d and 1.2 [@edelman2016cfg]. Code correct under one library version can therefore
resolve a different entry under the next, and the symptom is a changed value, not an elaboration
error.

The confusion cost shows in the literature itself. Cooper and Marriott wrote their DVCon paper
because the database "often confuses engineers new to the methodology" [@cooper2014cfgdb], and
Glasser published another the same year titled *Configuration in UVM: The Missing Manual*
[@glasser2014cfg]. Reading two explanatory papers in one year as a measure of how much explanation
the API needs is this book's inference from the publication record, not a finding either paper
states.

The structural cost compounds. No declaration records the dependency, so nothing fails at
elaboration when a requirement goes unmet, and nothing tells a reviewer which components a `set`
was meant to reach.

## Worked example

`examples/cfg-explicit-wiring/before.sv` shows the smell in fifty lines. A test publishes one
`link_cfg` on the scope `"*"`, and the environment, four lane agents and their drivers fetch it
back: nine `get` calls for one handle, 2N+1 for N lanes. `after.sv` is the fixed form and the
directory's `README.md` narrates the steps.

## Refactoring

Apply `cfg-explicit-wiring`, Explicit Dependency Wiring, in three steps. Remove the `get` calls
from the leaves and leave each dependency as a plain typed member. Have each parent assign its
children's members immediately after `create`, and have each child check the injected handle
against null at the top of its `build_phase`, so an unwired child names itself. Keep one
exact-scope `set` and `get` pair at the test-to-env boundary. Where the dependency is a bundle of
scalars, apply `cfg-config-object`, Config Object per Agent, first so there is a single object to wire.

## Detection hint

Two greps. Flag any `uvm_config_db::get` in a class that is neither an environment nor a test,
which catches the leaf lookups. Flag any `set` whose scope argument is `"*"` alone, as opposed to a
path ending in a wildcard. For review rather than a script, a third signal is one key name
appearing in `get` calls in more than one class of a hierarchy: the handle is resolved repeatedly
instead of passed down once.
