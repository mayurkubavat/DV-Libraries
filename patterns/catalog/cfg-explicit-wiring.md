---
id: cfg-explicit-wiring
kind: pattern
name: Explicit Dependency Wiring
chapter: 6
layer: configuration
se_principles: [dependency-injection, dependency-inversion, explicit-dependencies]
fixes: [cfg-service-locator]
fixed_by: []
evidence: contested
se_origin: [fowler2004di, martin2002agile]
dv_known_uses: [edelman2016cfg, edelman2020guidelines]
example: examples/cfg-explicit-wiring
---
## Intent

Make each parent assemble its children and hand them what they depend on, so no component below
the environment boundary looks up its own dependencies.

## Problem and forces

Fowler separates two ways a component can obtain a collaborator [@fowler2004di]. In Dependency
Injection an assembler populates the dependency from outside, by constructor, setter or interface
injection. In Service Locator the component asks a locator for what it needs. The difference is
direction: either the assembler knows what the component needs, or the component knows what key to
ask the registry for.

`uvm_config_db` is a Service Locator by that definition. A component calls a static method on a
global registry, passes a string path and a string field name, and receives a handle or a zero.
No caller is involved, and nothing outside the component's own `build_phase` records that the
dependency exists. That reading is this book's, not a claim made in any DV paper surveyed here.

Three forces make the locator the UVM default and make it expensive at scale.

**The dependency set is invisible in the type.** A component declares `link_cfg cfg;` whether the
handle arrives by assignment or by lookup. Nothing in the class header, the constructor signature
or the factory registration says the class will fail without a `link_cfg`. The contrast with the
`cfg-config-object` entry is worth stating: that pattern gives the configuration a type, this one
gives the dependency an owner. A typed config object still pulled by string from a leaf component
is half the job.

**The failure is reported far from its cause.** A `get` that misses fails inside the component that
asked. With a wildcard `set` and lookups at several levels, one missing key produces a message per
level, or none where a caller ignores the return value, and the reader of the log reconstructs
which `set` was supposed to match which path.

**The rules are version-dependent.** Edelman and Hansen explain how lookup, precedence and
first-wins against last-wins behaviour differ between UVM 1.1d and 1.2 [@edelman2016cfg]. Code that
resolved correctly under one library version can resolve differently under the next, and the
difference appears as a silently changed value rather than an elaboration error. The same paper
calls `uvm_config_db` a complex machine used by every SystemVerilog UVM testbench that is hard to
debug and complex to understand [@edelman2016cfg]. It reports the difficulty without naming the
locator shape as the cause, so that step is this book's argument, not a cited finding.

## Structure

The environment is the assembler. Its `build_phase` constructs each child through the factory and,
on the next line, assigns the handles it depends on. Dependencies are public typed members
rather than constructor arguments, because `uvm_component` fixes the constructor signature to a
name and a parent. Setter injection is the form of Fowler's three that survives that signature.
Constructor injection does not, because the factory calls `new(name, parent)`.

Each child checks its injected handles at the top of its `build_phase` and treats a null as fatal,
turning a wiring mistake into a message naming the component missed. One `uvm_config_db` pair
survives, at the test-to-env boundary.

```systemverilog
function void build_phase(uvm_phase phase);
  if (!uvm_config_db#(link_cfg)::get(this, "", "cfg", cfg))   // the one boundary lookup
    `uvm_fatal("CFG", "link_env needs a link_cfg from the test")
  lanes = new[cfg.lanes];
  foreach (lanes[i]) begin
    lanes[i] = lane_agent::type_id::create($sformatf("lane%0d", i), this);
    lanes[i].cfg = cfg;                                        // assembler wiring
  end
endfunction
```

## Worked example

`examples/cfg-explicit-wiring` holds the pair. In `before.sv` a test publishes one `link_cfg` on
the scope `"*"` and three levels fetch it back: the environment, each of the `cfg.lanes` agents,
and each agent's driver. With the default of four lanes that is nine `get` calls for one published
handle, 2N+1 for N lanes. The driver's whole `build_phase` is the lookup.

`after.sv` applies the three steps narrated in the example's `README.md`. Delete the leaf lookups
and leave `cfg` as a plain member, so the driver's `build_phase` holds only a null check. Assign
each child's `cfg` in the same block that creates it. Keep one exact-scope `set` at
`"env"` and one matching `get`. Nine lookups become one, the wildcard disappears, and the null
checks name any child its parent failed to wire.

## Consequences

Dependencies become greppable. An engineer asking what a `lane_agent` needs reads its member
declarations and the one place a parent assigns them, rather than searching for string literals.
The wiring is ordinary SystemVerilog, so a handle assigned to the wrong type is a compile error
rather than a `get` that returns zero. A missing dependency names the component that was not wired.
Removing the leaf `get` calls removes their path matching against stored entries, and the surviving
`set` matches one instance path.

The costs are real. A parent must know what its children need, which is acceptable because it
constructed them, but it couples the parent to each child's requirements: adding a dependency to a
driver means editing the agent too. Factory overrides sharpen this. A derived component that adds a
dependency its base did not have is invisible to the parent doing the wiring, so the override must
either be satisfied by the base's wiring or come with a matching change at the assembler. A locator
hides that problem rather than solving it, because the override's extra `get` silently reaches a
key nobody set.

## When not to use it

Keep the locator at the test-to-env boundary. A test that wired the environment's children by hand
would have to know the environment's internal structure, which is the coupling the environment
exists to contain. One `set` and one `get` across it buys the test independence from everything
below. The pattern removes lookups beneath the boundary, not the boundary itself.

Values originating outside the class hierarchy have no assembler. A plusarg layer, a command-line
verbosity switch or a value published by a top-level module has no parent component that could
inject it. Read those where they enter and pass them down.

Encrypted or vendor-delivered VIP cannot be wired. When the component needing the handle is
compiled code whose `build_phase` you cannot edit, its documented `config_db` key is the interface
it offers, and the move is to publish at the narrowest scope the VIP will match. The same applies
while migrating a large bench: a subtree still pulling by string is not a failure of the pattern so
long as the boundary where it does so is named.

## Smell it prevents

`cfg-service-locator`, Service Locator Everywhere: `uvm_config_db::get` calls in leaf components,
wildcard `set` calls from the test, and one key fetched independently at several levels of a
hierarchy.

## Known uses

The direct DV support is partial. Edelman and Spear's guideline paper includes using the provided
set and get methods, and grouping values into config objects rather than individual `config_db`
entries, among its thirteen numbered recommendations [@edelman2020guidelines]. Those reduce the
number of lookups without changing who performs them.
Edelman and Hansen go further in diagnosis, treating the database as the thing that needs fixing
and proposing a simpler implementation with trace output [@edelman2016cfg], though their remedy
improves the locator rather than replacing it with an assembler.

No DV paper surveyed for this catalog states the assembler form as a pattern, and the survey found
no DV framework offering a typed assembler or compile-time-checked wiring. This entry is a transfer
from software engineering, not a report of DV practice.

## SE origin and evidence

The software-engineering origin is Dependency Injection as Fowler defines it, with Service Locator
as the alternative he contrasts it against [@fowler2004di]. The principle underneath is the
Dependency Inversion Principle, one of the five Martin gives a chapter each: depend on
abstractions, and point the direction of dependency away from concrete detail [@martin2002agile]. A
UVM component that names `uvm_config_db` depends on a concrete global registry. One that declares a
typed member depends only on the type it was given.

Evidence tier: **contested**, because dependency injection showed no measurable coupling benefit in
the wild and carries an anti-pattern catalog of its own. A study of 34 Java projects found the
practice uncommon and, where used, not measurably better on coupling metrics [@yang2008di], and a
catalog of twelve dependency injection anti-patterns, service locator abuse and hidden dependencies
through globals among them, documents bad injection raising coupling rather than lowering it
[@laigner2021di]. The case here therefore rests on debuggability, not measured coupling: a
dependency established in one named place is reported there when missing, and the version-dependent
resolution rules of the database [@edelman2016cfg] stop applying to components wired by hand.
