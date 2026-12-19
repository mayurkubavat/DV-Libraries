---
id: cfg-parameter-leakage
kind: smell
name: Parameter Leakage
chapter: 6
layer: configuration
se_principles: [information-hiding, shotgun-surgery]
fixes: []
fixed_by: [cfg-abstract-bfm]
evidence: moderate
se_origin: [fowler2018refactoring]
dv_known_uses: [yun2013paramif, timi2015ifpoly, goyal2024tlm]
---
## Symptom

RTL parameters appear in class headers that have nothing to do with the pins. `#(DW, AW)` is on the
driver, then the monitor, then the agent, then the environment, often the sequences too.
Configuration database keys carry them as well, as `uvm_config_db#(virtual bus_if #(DW, AW))`, so
the key's type encodes the widths.

The tell that parameters are leaking rather than being used is that intermediate classes never
read them. An agent parameterized on `DW` and `AW` passes them to the driver it creates and touches
them nowhere else. They are in its header because a member's type demanded it, not because the
agent has width-dependent behaviour.

At the environment, `bus_agent #(32, 16)` and `bus_agent #(64, 40)` are unrelated types with no
common base, so they cannot share an array.

## Why it happens in DV

Parameterizing RTL is normal and correct, and an interface fanning out to it is written the same
way. Nothing warns that a parameter crossing into the class world behaves differently from one
staying in RTL.

Once it crosses, the language enforces the spread. A virtual interface member cannot be declared
without naming its parameters, and the type must match the interface instance exactly, so every
class holding the handle takes them into its header and passes them on.

The factory makes each combination permanent. `uvm_component_param_utils(bus_driver#(DW, AW))`
registers one type per specialization, so an override written for the 32-bit driver does not reach
the 64-bit one.

## Cost

**Changing a width is Shotgun Surgery.** Fowler's catalog names the smell where one change forces
many small edits scattered across classes [@fowler2018refactoring]. Adding or changing a width
touches every class from the interface up to the environment, each edit mechanical and easy to get
half right.

**Encapsulation breaks in the direction that matters.** Yun and Zhang report that parameterized
interfaces force parameters into almost every UVM class, so higher-level components need detailed
knowledge of lower-level components, which they call not quite compatible with the idea of
encapsulation [@yun2013paramif]. Information hiding asks a module to hide the decisions most likely
to change; a bus width is such a decision, and this shape publishes it to the whole hierarchy.

**Variants get copied instead of abstracted.** Timi argues that a virtual interface couples a
driver to one interface type, so protocol variants force what the post calls clipboard-based
inheritance [@timi2015ifpoly]. A copied driver is another place every later fix must reach.

**The same leakage is documented elsewhere in UVM.** Goyal and Refice report that UVM TLM lacks
compile-time checks for port and interface compatibility and leaks APIs between interfaces, and
rebuild it with interface classes so illegal connections fail at compile time [@goyal2024tlm]. That
paper is about TLM ports; reading the two as one untyped-boundary failure is this book's inference,
not a claim it makes.

## Worked example

`examples/cfg-abstract-bfm/before.sv` shows the smell in forty-five lines. Three declarations carry
`DW` and `AW`: the interface, `bus_driver` and `bus_agent`. Only two places read their values, the
interface's signal declarations and the driver's pin assignments. Everywhere else they ride inside
type names. `soc_env` declares `bus_agent #(32, 16)` and `bus_agent #(64, 40)` as two members.
`after.sv` is the fixed form; the directory's `README.md` narrates the steps.

## Refactoring

Apply `cfg-abstract-bfm`, Abstract BFM Boundary, in four steps. Declare an abstract `bus_bfm` class
with one `pure virtual` method per pin operation, plus an accessor for any parameter a class still
needs. Declare the implementation inside the interface, where the parameters are already in scope,
and move the pin-touching code there. Delete the parameter lists from the driver and the agent,
giving each an abstract handle. Publish that handle once at the DUT boundary.

## Detection hint

Two checks. Flag any `uvm_component` subclass whose parameters reach only a `virtual interface`
member and no expression in the body; those are carried, not used. Flag any
`uvm_config_db#(virtual ... #(` whose type argument names parameters, since the key type then
differs per instance. For review, one signal suffices: the same parameter name in three or more
class headers on one vertical path.
