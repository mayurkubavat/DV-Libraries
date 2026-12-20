---
id: cfg-abstract-bfm
kind: pattern
name: Abstract BFM Boundary
chapter: 6
layer: configuration
se_principles: [dependency-inversion, program-to-interface, information-hiding]
fixes: [cfg-parameter-leakage]
fixed_by: []
evidence: contested
se_origin: [gamma1994, martin2002agile, mikhajlov1998fragile]
dv_known_uses: [rich2008abstractbfm, rich2012missinglink, yun2013paramif, timi2015ifpoly, vance2017harness]
example: examples/cfg-abstract-bfm
---
## Intent

Make the testbench depend on an abstract bus-functional API and keep the concrete, parameterized
implementation at the DUT connection, where the pins and parameters already are.

## Problem and forces

A parameterized SystemVerilog interface produces a virtual interface type that carries the
parameters too, so a driver holding `virtual bus_if #(DW, AW)` must be parameterized, the agent
declaring it must be, and so on up the tree. Yun and Zhang report the result directly:
parameterized interfaces force parameters into almost every UVM class, so higher-level components
need detailed knowledge of lower-level components, which they call not quite compatible with the
idea of encapsulation [@yun2013paramif].

Three forces make this the default and make it expensive.

**The handle's type becomes the component's type.** A virtual interface member cannot be declared
without naming its parameters, and naming them pushes them into the enclosing class header. The
leak is not a style slip; the type system requires it. Rich states the counterpart property of the
fix, that abstract classes decouple components from interface parameter overrides
[@rich2012missinglink].

**Two widths mean two unrelated types.** `bus_agent #(32, 16)` and `bus_agent #(64, 40)` are
specializations of one class but are not related by inheritance, so they share no base a container
could hold. An environment instantiating both declares two named members, repeats every operation
on each, and cannot iterate over them or add a third width without an edit. That container
argument is this book's reading; the sources report the coupling, not this consequence.

**Protocol variants push the code toward copying.** Timi argues that a virtual interface couples a
driver to one interface type, so protocol variants force what the post calls clipboard-based
inheritance: variants made by copying a driver rather than by implementing a shared abstraction.
The proposal is an abstract proxy of accessor methods, so variants implement one abstract API
[@timi2015ifpoly].

## Structure

The **contract** is an abstract class. `virtual class bus_bfm extends uvm_object` declares one
`pure virtual` method per operation the class world performs on the pins. Here that is two: a
`drive` task taking a `bus_item`, and a `data_width` function returning an `int`. The second exists
so a class that may not name `DW` can still obtain its value, as a method result, not a type
parameter.

The **implementation** is a class declared inside the interface. Rich and Bromley put the concrete
BFM subclass inside the module or interface next to the DUT, so the testbench depends only on the
abstract API, minimizing its dependence on details of the DUT's connections [@rich2008abstractbfm].
Putting the class body inside `bus_if` also puts `DW` and `AW` in its lexical scope, so `bfm_impl`
reads them without any declaration naming them. That scoping step is a language property, not a
claim either source makes.

The **consumers** are unparameterized. `bus_driver` and `bus_agent` have no parameter list and each
holds a `bus_bfm bfm` member. The agent null-checks the handle with `uvm_fatal` before creating the
driver, then assigns `drv.bfm`, so an unwired agent names itself rather than dereferencing null
later. Because the agent is one type, `soc_env` declares `bus_agent agts[string]`.

The **boundary** publishes the handle: one `uvm_config_db#(bus_bfm)::set` in the top module per
interface instance, and the matching `get` in the environment. The example stops at the `get`
calls; a top module needs a clock generator and a DUT.

```systemverilog
virtual class bus_bfm extends uvm_object;      // contract
  pure virtual task drive(bus_item it);
  pure virtual function int data_width();
endclass
interface bus_if #(parameter int DW = 32, parameter int AW = 16) (input logic clk);
  logic [AW-1:0] addr; logic [DW-1:0] wdata; logic valid;
  class bfm_impl extends bus_bfm;              // implementation, parameters in scope
    task drive(bus_item it);
      @(posedge clk); addr <= it.addr[AW-1:0]; wdata <= it.data[DW-1:0]; valid <= 1;
    endtask
    function int data_width(); return DW; endfunction
  endclass
  bfm_impl bfm = new();
endinterface
```

## Worked example

`examples/cfg-abstract-bfm` holds the pair. In `before.sv` one bus protocol is driven at two widths.
Three declarations carry the parameters: the interface's own, and the lists on `bus_driver` and
`bus_agent`. The environment declares `bus_agent #(32, 16)` and `bus_agent #(64, 40)` separately,
and the driver fetches `virtual bus_if #(DW, AW)` from the configuration database, so the key's
type carries the widths too.

`after.sv` applies the four steps narrated in the example's `README.md`. Three parameter lists
become one. Two agent types become one, held in a string-keyed array. The clock wait and the three
signal assignments move into `bfm_impl`, inside `bus_if`, the only place left that names `DW` or
`AW`.

## Consequences

The gain is one type for every width and one place where widths exist. A third bus instance adds an
interface instantiation, one `set`, and one `get` line in the environment, which must learn the new
key. No driver or agent changes. A factory override of `bus_driver` applies to every instance,
because there is one registered type rather than one per specialization. A stub implementation of
`bus_bfm` also goes wherever a real one would.

The cost is method-only access to the signals [@rich2012missinglink]. Anything the class world
wants from the pins must exist as a method on the contract, so peeking at an arbitrary signal needs
an explicit accessor on the abstract class and on every implementation.

Publication belongs with the code that binds the interface to the DUT. Vance and colleagues
describe a harness that encapsulates interfaces, binds them and publishes virtual interfaces, so
connections reuse from block to chip without edits [@vance2017harness]. Publishing a BFM handle
from that harness instead is this book's extension, not a form the paper describes.

## When not to use it

**A single-instance block bench with one width.** With one interface instance and no second
configuration the parameters never multiply, so the virtual interface costs nothing. The abstract
class adds a type and an indirection for a problem that has not appeared.

**A monitor sampling many signals at arbitrary times.** The method-only access cost falls hardest
here. A monitor watching a dozen signals needs a dozen accessors on the contract, each a place the
abstraction can drift from the pins. A virtual interface handing the monitor the whole bundle is
clearer. Mixing the two styles is defensible if the choice is written down: Rich's advice across
the DUT-connection family is to be as consistent as possible and document the decisions
[@rich2012missinglink].

**An encrypted or vendor-delivered interface.** The pattern needs a class declaration inside the
interface. When it ships as protected source, or as a file the project may not edit, there is
nowhere to put `bfm_impl`; the move is a wrapper interface that instantiates the vendor one and
hosts the BFM.

## Smell it prevents

`cfg-parameter-leakage`, Parameter Leakage: RTL parameters in the headers of drivers, monitors,
agents and environments, and in `uvm_config_db` key types, because a parameterized virtual
interface pulled them up the tree.

## Known uses

Rich and Bromley give the original form: an abstract base class with virtual methods, the concrete
subclass inside the module or interface next to the DUT, and a testbench depending only on the
abstract API [@rich2008abstractbfm]. Rich's later paper compares virtual interfaces, abstract
classes and direct connection [@rich2012missinglink]. Yun and Zhang reach a class abstraction of
the interface from the parameter problem at AMD [@yun2013paramif], Timi an abstract proxy of
accessor methods from the protocol-variant problem [@timi2015ifpoly]. Vance and colleagues put
interface encapsulation and publication in a harness for vertical reuse [@vance2017harness].

## SE origin and evidence

The software-engineering origin is the Gang of Four maxim: program to an interface, not an
implementation [@gamma1994]. The principle underneath is the Dependency Inversion Principle, one of
the five Martin gives a chapter each: depend on abstractions, away from concrete detail
[@martin2002agile]. A driver holding `virtual bus_if #(DW, AW)` depends on a concrete parameterized
connection; one holding `bus_bfm` depends on a declared contract.

Evidence tier: **contested**, the grade `cfg-explicit-wiring` gives the same origin. The ranked
evidence list bands SOLID and dependency injection there. A study of 34 Java projects found the
practice uncommon and, where used, not measurably better on coupling metrics [@yang2008di]. A
catalog of twelve dependency injection anti-patterns documents bad injection raising coupling
rather than lowering it [@laigner2021di]. Adherence cannot be operationalised reliably, and the one
direct controlled experiment measures comprehension, not maintenance cost.

The neighbouring strong-band result does not carry over. Deep inheritance hierarchies raise
maintenance cost, with composition over inheritance as the supported response, backed by the
fragile base class problem [@mikhajlov1998fragile]. That line argues for replacing implementation
inheritance, which this pattern does not do: `bfm_impl` still extends `bus_bfm`.

Three independent DV groups reach this design from different starting problems: Rich and Bromley,
Yun and Zhang, and Timi. Their agreement raises confidence in the practice, but none measures the
result, so it does not raise the tier.
