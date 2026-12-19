---
id: agt-monitor-that-drives
kind: smell
name: Monitor That Drives
chapter: 7
layer: agents
se_principles: [side-effects, the-blob, hidden-coupling]
fixes: []
fixed_by: [agt-passive-monitor]
evidence: moderate
se_origin: [meyer1997oosc, brown1998antipatterns]
dv_known_uses: [litterick2013reuse]
---
## Symptom

An assignment to an interface signal inside a class that extends `uvm_monitor`. That is the first
sign, and two more travel with it.

The monitor writes a field of an object it shares with another component, usually a configuration
object, and another class waits on that field. Neither class names the other, so the coupling is
invisible from either end.

Removing the monitor changes the waveform. This is the test that settles it: if taking the observer
out of the testbench alters what the DUT sees, the observer was never one.

## Why it happens in DV

The protocol is reactive, so something in the agent has to answer the bus, and the monitor has
already decoded the request that determines the answer. The information is in the right class at
the right clock edge, and the response is one statement away.

The alternative looks like duplication. A responder that subscribes to the monitor has to be told
what was seen and then has to resynchronise to the bus, which reads as writing the protocol twice
to get the same edge. That the second class is what makes the first one reusable is not visible at
the moment the shortcut is taken.

## Cost

The monitor stops being a query. Meyer's command-query separation holds that asking a question
returns a result and changes nothing, so asking it twice is safe; a monitor that answers the bus
breaks that, and the second instance is the proof. The principle is stated in the book the research
note records for the Open-Closed Principle [@meyer1997oosc], and attributing command-query
separation to it here is this book's own reading of that source rather than something the note
records. The class also accumulates: pins, decode, response policy and shared state in one
component is the shape Brown and colleagues catalog as The Blob [@brown1998antipatterns].

The cost specific to DV is reuse that cannot happen. An agent is carried from block to chip by
being instantiated passive beside whatever already drives the pins, and Litterick organises his
reuse guidelines by concern with active and passive configuration among them, reporting that
"consistent efficient reuse is simply not being achieved in many companies" [@litterick2013reuse].
A monitor that answers the bus has no passive form, so the instance meant to observe competes with
the real responder instead. The concrete failure, two monitors pulling the same acknowledge line
low on one address phase, is this book's example and not a case Litterick measures.

Nothing catches it today. The research note on standards and lint lists "checking inside a driver,
stimulus inside a monitor" first among the structural concerns no current tool checks; that list is
the note's own, assembled from what the surveyed style guides, testbench linters and open lint
tools cover, and it is not a published study of tool coverage.

## Worked example

`examples/agt-passive-monitor/before.sv` is the smell in 72 lines. `i2c_monitor` decodes the
address phase and publishes an `i2c_item`, which is the half that belongs there, and then makes
three assignments to state it does not own: two to `vif.ack_n`, pulling it low and releasing it,
and one to `i2c_cfg.ready`, the shared field `i2c_driver` waits on. `i2c_agent` builds the monitor
and the driver and never reads `is_active`. `after.sv` is the fixed form and the directory's
`README.md` narrates the steps.

## Refactoring

Apply `agt-passive-monitor`, Passive Monitor, in three steps. Find every assignment in the monitor
whose target is not the monitor's own field or the item it is building; in the example there are
three. Move the interface writes into a responder that subscribes through an analysis imp and holds
the pins itself. Replace each shared-state write with a field of that responder, set by its `write`
method, which deletes the shared object along with the coupling through it.

## Detection hint

Two checks and one carve-out. Flag an assignment, blocking or non-blocking, whose target is a
member select on a virtual interface handle inside a class extending `uvm_monitor`, which a parser
finds by walking the inheritance chain. Flag a `uvm_monitor` subclass that assigns to a field of a
component or object handle it did not construct, the configuration object being the usual one. The
carve-out is the monitor's own state: fields it declares, and the transaction it is assembling
before publication, are not this smell.
