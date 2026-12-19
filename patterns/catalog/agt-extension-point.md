---
id: agt-extension-point
kind: pattern
name: Documented Extension Point
chapter: 7
layer: agents
se_principles: [open-closed, template-method, api-design, yagni]
fixes: [agt-callback-sprawl, agt-whole-driver-override]
fixed_by: []
evidence: contested
se_origin: [meyer1997oosc, gamma1994, bloch2006api, fowler2015yagni]
dv_known_uses: [kumar2015callbacks, edelman2022polymorphism, ohana2013advice, sutherland2015subset]
example: examples/agt-extension-point
---
## Intent

Publish a small set of documented hook methods as a component's extension contract, and make
nothing else about the component a supported way to change what it does.

## Problem and forces

A reusable driver decides once, for everybody, how a user may change it. UVM offers three surfaces:
a callback chain, a factory type override, and a virtual method overridden in a subclass. Four
forces decide between them.

**The mechanisms are not interchangeable.** Kumar and colleagues put two of them side by side:
callbacks add behaviour to logic that already exists, and the factory substitutes a type before the
component is built [@kumar2015callbacks]. Their recommendation to VIP authors is the thing this
entry names: expose virtual hooks so a user can take either route.

**Both mechanisms the methodology ships carry a stated cost.** The background section of a granted
patent rejects the callback chain because callbacks "compromise performance through hierarchical
access overhead", and rejects replacing the driver because that means "increased redundancy of the
code" [@siliconch2022patent]. Neither cost is measured there; a vendor asserts both while claiming
an improvement over them, so they are claims.

**A hook costs one line to add and keeps charging.** Speculative Generality in Fowler's catalog is
exactly this, hooks that exist in case and are used once or never [@fowler2018refactoring]. This
entry's `before.sv` declares seven and calls three.

**A published hook is permanent.** Two of Bloch's rules for public interfaces bear on sizing one:
"when in doubt, leave it out", and "public APIs are forever" [@bloch2006api]. A virtual method on a
released VIP class is public in exactly that sense, because somebody may already have overridden
it. YAGNI supplies the price list, a presumptive feature carrying a cost of build, of delay, of
carry and of repair; it is the cost of carry a hook nobody overrides goes on collecting
[@fowler2015yagni].

The force pulling the other way is the open-closed principle. Meyer's original form asks that a
module be closed for use and open for extension, through inheritance [@meyer1997oosc]. Read alone
it argues for more hooks, since each is another thing a user can change without editing. This book
takes the principle to fix the shape of the extension surface and YAGNI to fix its size.

## Structure

Four roles, none a registry.

The **extension-point table** is a comment block above the class, one row per hook, naming the
hook, when the component calls it, and which fields it may change. It is the whole published
contract.

The **hooks** are named virtual methods on the component itself, each with an empty body and a
one-line contract comment repeating its row. There are as few as the variants already asked for
need, which in the example is two.

The **template method** is the component's own `run_phase`, which runs the protocol and calls each
hook where the table says. Those calls are the only places the contract invites a subclass into.

The **extender** is a user subclass whose only behaviour is one overridden hook.

```systemverilog
// on_beat   once per data beat, after it.data is set  it.data
// on_resp   once per burst, after the response phase  it.resp
virtual function void on_beat(axi_item it); endfunction
virtual function void on_resp(axi_item it, bit ok); endfunction
task run_phase(uvm_phase phase);
  forever begin
    it.addr = 8'hA0; #10;
    for (int b = 0; b < 4; b++) begin #10; it.data = 8'(b); on_beat(it); end
    #10; it.resp = resp_in; on_resp(it, it.resp == 2'b00);
  end
endtask
```

## Worked example

`examples/agt-extension-point` holds the pair, an AXI-like write driver.

`before.sv` is 78 lines and 7 classes. The extension surface is a callback base class, `axi_cb`,
declaring 7 hook methods, and a queue `axi_cb cbs[$]` the driver's `run_phase` walks with a
`foreach` at three points. Of the 7 hooks, 3 are called and 2 of those are overridden; the other 5
are overridden by nothing, and 4 of the 5 are called by nothing either. Two concrete callbacks are
pushed in from two places, `axi_env.build_phase` and `axi_test.end_of_elaboration_phase`, and their
`on_beat` methods disagree about `it.data`: one reads it and the other overwrites it, so what the
reader saw is fixed by the push order, and the push order by the phases the two sites sit in rather
than by anything either call states.

`after.sv` is 56 lines and 4 classes, and the directory's `README.md` lists the four steps. Only
the hooks something overrides survive, `on_beat` and `on_resp` on `axi_driver` itself, each with
its contract above it and again in the table above the class. `axi_cb`, the queue, all three
`foreach` loops and both registration sites are deleted. The variant becomes `axi_driver_err_inject
extends axi_driver`, whose only behaviour is the overridden `on_beat`.

Hook methods go from 7 to 2, registration sites from 2 to 0, and classes from 7 to 4. The stub has
no factory override API, so `after.sv` names `set_type_override_by_type` in a closing comment and
has the test construct the variant directly, which is the half that compiles.

## Consequences

A user reads one table and is done, and everything outside it can change between releases without
breaking anybody [@bloch2006api].

An override is local and visible. The one method the variant declares is the one thing it disagrees
with, and nothing is traced through a queue to learn what runs.

The costs are the same property from the other side. A customization the author did not anticipate
needs a new hook and a release, and until then the user has no supported route. Two independent
customizations of one instance cannot both be subclasses of it, so a team needing both composes
policy objects the hook delegates to, which is `fnd-compose-over-inherit`, Composition over
Inheritance, rather than a chain of callbacks. The hook set is a guess, and a wrong guess is found
late.

## When not to use it

A component with one user and one variant does not need it; a plain subclass is cheaper. Prechelt
and colleagues' rule from their maintenance experiment is the general form: use a pattern only when
the flexibility it buys is actually needed [@prechelt2001patterns]. Nor should hooks be published
ahead of a request: YAGNI's cost of carry falls on exactly the hook added for a user who has not
asked yet [@fowler2015yagni]. A hook waits for its second user.

It does not reach an instance the user cannot subclass or substitute. Encrypted VIP is the honest
case: if the class cannot be extended and the component building it cannot be replaced, a hook on
that class is unreachable, and a registration call made from outside is the only surface left. That
is what callbacks are genuinely for, and why this entry treats them as a mechanism with a cost
rather than a mistake.

## Smell it prevents

`agt-callback-sprawl`, Callback Sprawl: a callback base class with more hooks than anything
overrides, registrations scattered across files, and two callbacks sharing one field. Naming the
supported hooks and deleting the registry removes all three.

With `agt-driver-state-machine` it is also the second fixer of `agt-whole-driver-override`,
Whole-Driver Override. Driver as Protocol State Machine answers the variant that disagrees with a
phase of the protocol; Documented Extension Point answers the one that disagrees with something
smaller, a response code or a retry decision, by giving that decision a named method to override
instead of a whole `run_phase` to copy.

## Known uses

Kumar and colleagues come closest to recommending this pattern directly, advising VIP authors to
expose virtual hooks so users can choose either mechanism [@kumar2015callbacks]. Edelman adds new
transactions and sequences to an existing testbench through factory overrides and virtual methods
while "not changing any existing code" [@edelman2022polymorphism]; that is sequences rather than
drivers, and this entry claims no more. Ohana is the known use of the alternative, an
aspect-oriented framework attaching before and after advice to class methods in SystemVerilog as a
substitute for inheritance-based overriding [@ohana2013advice]; that it is what a team builds when
the hooks it wants are missing is this book's inference.

Sutherland and Fitzpatrick supply the argument at library scale. UVM has more than 350 classes, 900
functions and 100 tasks, and only a small portion is meant for direct use, which is why they define
a practical subset [@sutherland2015subset]. A surface that large gets cut down by its readers, and
a driver's hook list is the same problem in miniature.

## SE origin and evidence

The open-closed principle is Meyer's, in the form asking a module to be closed for use and open for
extension through inheritance [@meyer1997oosc], which is the shape of a subclass overriding one
hook. Template Method is the GoF pattern in which a fixed skeleton method calls steps subclasses
may replace [@gamma1994], which is the shape of `run_phase` calling `pre_addr` and `on_resp`; this
book's notes map UVM's hook methods onto it.

Evidence tier: **contested**, twice over in the ranked list of the research notes. The open-closed
half falls under contested item 2, SOLID and dependency injection as measurable quality drivers:
dependency injection showed no measurable coupling benefit across 34 open-source Java projects
[@yang2008di], it has an anti-pattern catalog of its own [@laigner2021di], and adherence is not
reliably measurable. The Template Method half falls under contested item 1, design patterns as a
maintainability improvement. Zhang and Budgen's systematic review finds the experimental base thin
and the maintainability results mixed, naming Observer, Composite and Visitor among those with any
experimental support [@zhang2012patterns]. Template Method is not among them. Vokac and colleagues
found the effect pattern-specific rather than uniform [@vokac2004patterns], and Khomh and
colleagues found practitioners rating patterns as negative for expandability, simplicity and
understandability [@khomh2008patterns].

The DV sources do not close that gap; all four describe practice. None measures whether a
documented hook list costs less to maintain than a callback registry.

Callback Sprawl is graded separately, at **moderate**. It is below strong because its structural
half is a named smell rather than a measured one [@fowler2018refactoring] and its performance cost
is one vendor's unmeasured assertion [@siliconch2022patent]. It is above contested because the
ranked list's strong item 5 covers smells in general, correlating them with change- and
fault-proneness at scale.
