---
id: cfg-typed-config
kind: pattern
name: Typed Validated Configuration
chapter: 6
layer: configuration
se_principles: [fail-fast, invariants, immutability, builder]
fixes: [cfg-mutable-after-build]
fixed_by: []
evidence: moderate
se_origin: [gamma1994, fowler2018refactoring]
dv_known_uses: [prathik2024multiagent, edelman2020guidelines]
example: examples/cfg-typed-config
---
## Intent

Make a configuration object state its own invariants, check them once before simulation starts,
and hold nothing that changes afterwards.

## Problem and forces

The `cfg-config-object` entry gives an agent one typed object instead of a scatter of database
keys. Nothing in that move stops the object growing, and nothing says when it is finished. Two
independent failures follow.

**The type system checks fields, not combinations.** Declaring `lanes` as `int unsigned` says
nothing about which widths the protocol allows, and a flit-mode `bit` says nothing about the
generation it requires. SystemVerilog does have a construct for a relation across fields, the
constraint block, and `cfg.randomize(null)` evaluates one against the current values without
randomizing them. But constraints run only when something calls `randomize`, and a configuration
assembled field by field in `build_phase` calls it nowhere. So the rules stay in comments, and an
illegal combination surfaces when the traffic looks wrong.

**The config handle is the most widely shared in the bench, which makes it the cheapest channel
for anything.** That is the pattern's own success working against it. Prathik and colleagues
describe a multi-agent verification IP for PCIe 6.0 and CXL whose single `vip_common_config`
object is pushed to every agent and to the virtual sequencer, and into which the physical layer
agent writes the negotiated mode so upper layers branch on it [@prathik2024multiagent]. Their
paper presents the architecture as a success, reporting a 35 percent cut in development time
[@prathik2024multiagent]. Reading that feedback
path as an unsynchronised message bus rather than as configuration is this book's inference, not
a criticism the paper makes of its own design. Vendor practice in this book's research notes, from
sources not yet in its bibliography, points the same way: Cadence ships a graphical configurator,
Siemens a configurator and a facade layer, both because raw setup is tedious.

## Structure

The configuration class carries one `validate()` holding every cross-field rule. It collects
violations rather than aborting on the first, so a run with two illegal fields reports both in one
`uvm_fatal` naming each field and its value, then sets a private `m_frozen` flag that an
`is_frozen()` accessor exposes.

```systemverilog
function void validate();
  string errs = "";
  if (!(lanes inside {1, 2, 4, 8, 16}))
    errs = {errs, $sformatf(" lanes=%0d is not 1, 2, 4, 8 or 16;", lanes)};
  if (flit_mode && gen < 6)
    errs = {errs, $sformatf(" flit_mode set with gen=%0d, needs gen >= 6;", gen)};
  if (errs != "") `uvm_fatal("CFG", {get_name(), ":", errs})
  m_frozen = 1;
endfunction
```

The environment calls it from `end_of_elaboration_phase` and nowhere else. Two phases qualify,
that one and `start_of_simulation_phase`, both running after every `build_phase` and before any
`run_phase`; pick one. Components reading configuration during the run assert `is_frozen()` first,
so a deleted call site produces a message rather than a run that skipped its checks.

The freeze is an assertion, not a lock: SystemVerilog has no enforced immutability for public
class properties, so a run-time assignment still succeeds. Enforcing it takes `local` fields and a
setter per field that refuses writes once `m_frozen` is set, the direction Edelman and Spear point
when they recommend set and get methods over direct property access [@edelman2020guidelines]. What
removes the writes is the structural half: every fact negotiated during the run moves to a
separate state object with one writing component, and readers wait on it rather than poll the
configuration.

## Worked example

`examples/cfg-typed-config` holds the pair. In `before.sv` one `vip_common_cfg` carries four
fields and serves two purposes. The environment assigns `lanes = 3`, not one of the five legal
widths named in the field's own comment, and the run starts anyway. The physical layer agent
writes `flit_mode` and `cxl_mode` into the same object a hundred time units into `run_phase`, and
the virtual sequence reads `flit_mode` in that same time step with nothing ordering the two.

`after.sv` applies the three steps narrated in the example's `README.md`. The three rules that
were comments become the body of `validate()`, called once from `end_of_elaboration_phase`. The
two fields the physical layer wrote become `flit_active` and `cxl_active` on a new `link_state`
whose only writer is that agent, while `flit_mode` stays in the configuration as the mode the test
requested. The virtual sequence drops its configuration handle and waits on `st.cxl_active`. Two
writes outside `build_phase` become none.

## Consequences

An illegal configuration stops the run before time zero with a message naming each bad field and
its value, so the fix comes from the log rather than waveforms, and collecting violations costs
one iteration rather than one per bad field. The sequence's dependency on a negotiated fact
becomes a wait, which is reviewable and removes an intermittent ordering bug.

The costs are real. There is one more class per environment with negotiated state, and a handle to
wire into every component reading it. `validate()` is a second place to edit when a field is
added, and a field added without its rule is invisible: the method still passes, so the checking
looks complete when it is not. Keeping each rule beside the declaration it constrains is a
convention, not a check.

## When not to use it

A configuration holding two independent boolean knobs has no cross-field rule to write. An empty
`validate()` is worse than none, because a reader who sees the method assumes the combinations are
checked. Add it when the first rule appears.

A bench that deliberately reconfigures between run-time phases needs a different shape. A design
reset into a new mode mid-test has more than one configuration epoch, and freezing after
elaboration is wrong for it. It needs a named reconfiguration point with a single owner and a
`validate()` call at each one, so the invariants hold in every epoch.

Do not build a full Builder with fluent setters. Builder's payoff elsewhere is that the object
cannot be obtained until the required fields are supplied, but a UVM configuration object comes
from `type_id::create`, whose signature is fixed to a name, so there is no constructor a Builder
could guard. What is left is a second class per configuration with one setter per field, moving
the same assignments behind method calls and delaying the same failure by one phase. That is
Speculative Generality [@fowler2018refactoring], and this entry's own limit: validation belongs in
the configuration class, construction machinery does not.

## Smell it prevents

`cfg-mutable-after-build`, Config Mutated After Build: writes to a configuration object outside
`build_phase`, rules that live only in comments, and negotiated link state in fields named as
though a test had chosen them.

## Known uses

Prathik and colleagues give the industrial form of the problem rather than of the solution: one
mutable configuration object shared across every agent and the virtual sequencer, written by the
physical layer as it negotiates [@prathik2024multiagent]. The same paper reports that layer-based
modular implementation alone does not scale, because agents become bulky and difficult to maintain
[@prathik2024multiagent]. That observation is about the agents; reading it across to the shared
configuration object is this book's extension.

Edelman and Spear's thirteen numbered coding-guideline recommendations include using the provided
set and get methods rather than direct property access [@edelman2020guidelines], the mechanism an
enforced freeze would need. No DV paper surveyed for this catalog states validate-once-at-
elaboration as a pattern, and no testbench linter surveyed checks whether a configuration object
is written outside `build_phase`. The validation half is a transfer from software engineering.

## SE origin and evidence

The starting condition has two names in Fowler's catalog [@fowler2018refactoring]. Mutable Data
covers a field written from more than one place at times nobody recorded. Global Data covers a
handle reachable from every component in the subtree, which is what a configuration object shared
by an environment, its agents and its virtual sequencer is. Both prescribe narrowing who writes,
and when. The construction side originates in Builder, one of the twenty-three patterns in Gamma
and colleagues' catalog [@gamma1994], from which this entry takes the separation of building an
object from using it and rejects the rest.

Evidence tier: **moderate**, and the two halves earn it differently. Removing mutable global data
rests on the best-supported smell finding available: Khomh and colleagues measured smelly classes
as more change-prone across releases of two large systems [@khomh2009smells], which the research
notes' ranked list places among the strong results, qualified as usual by the effect shrinking
once size is controlled for [@sjoberg2013smells]. The fail-fast half has none. No study measures
validating a configuration at a phase boundary, and the design-pattern literature Builder belongs
to is itself contested. The tier is set by the weaker half.
