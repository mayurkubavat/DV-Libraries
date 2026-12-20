---
id: agt-driver-that-checks
kind: smell
name: Driver That Checks
chapter: 7
layer: agents
se_principles: [the-blob, divergent-change, cohesion]
fixes: []
fixed_by: [agt-single-responsibility]
evidence: strong
se_origin: [fowler2018refactoring, brown1998antipatterns, olbrich2010god]
dv_known_uses: [litterick2013reuse]
---
## Symptom

A `uvm_error` on a data value inside a class that extends `uvm_driver`. That is the first sign, and
three more travel with it.

The driver holds an expectation: a queue or a scalar of last-written data, filled on one item and
compared on the next. The compare may sit in a helper method with an innocent name, but the state
it reads was assembled by the class that drove the pins.

The driver has a `report_phase`, or a `check_phase`, printing counts it accumulated during the run.

The agent has no monitor, and `is_active` is never read in its `build_phase`. Those two go
together: once the driver is the only class that sees the bus, there is nothing left for the agent
to build when it is not driving, so the enum stays a field nobody consults.

## Why it happens in DV

The driver exists first. On the day the interface is brought up, the driver is the only class with
a virtual interface handle, so the first check written has one obvious place to live, and it is a
smaller edit than a new class.

The read-back is already in hand. A driver that issues a read has the response in a local variable
one line after driving the request, and comparing it there costs an `if` and no new connection.

A monitor looks like duplication. It re-derives from the pins what the sequence just told the
driver, which reads as writing the protocol twice. That an observer sharing the driver's
assumptions cannot catch the driver is not visible when the shortcut is taken.

## Cost

The driver becomes a god class, the shape Brown and colleagues catalog as The Blob
[@brown1998antipatterns]. Fowler's catalog names the cause twice over, as Divergent Change, one
class edited for several unrelated reasons, and as Large Class [@fowler2018refactoring]; the cure
is the extract-class move the Refactoring section below sets out. Olbrich and colleagues followed
god classes through three open-source systems and found they change more and carry more defects in
absolute terms, though fewer defects per line of code, so part of the harm is a size effect rather
than a smell effect [@olbrich2010god].

The cost specific to DV is reuse that cannot happen. An agent is carried from block to chip by
being instantiated passive, and a driver holding the checking cannot be left out without taking the
checking with it. Litterick organises his reuse guidelines by concern, active and passive
configuration among them alongside scoreboards, checks and coverage, and reports that "consistent
efficient reuse is simply not being achieved in many companies" [@litterick2013reuse]. The blocked
path from block to SoC is this book's account of one way that happens, not a case he measures.

Nothing catches it today. The research note on standards and lint lists "checking inside a driver,
stimulus inside a monitor" first among the structural concerns no current tool checks; that list is
the note's own, assembled from what the surveyed style guides, testbench linters and open lint
tools cover, and it is not a published study of tool coverage.

## Worked example

`examples/agt-single-responsibility/before.sv` is the smell in 74 lines. `spi_driver` defines four
methods beyond its constructor and `build_phase`: `drive`, `check`, `count` and `report_phase`. It
holds an expected-data queue it fills itself and three counters. `spi_agent` builds that driver,
holds no monitor and never reads `is_active`. `after.sv` is the fixed form and the directory's
`README.md` narrates the steps.

## Refactoring

Apply `agt-single-responsibility`, Single-Responsibility Agent, in four steps. Extract the
observation into a monitor that samples the pins, rebuilds the transaction and publishes it on a
`uvm_analysis_port`, assigning nothing back to the interface. Move the compare into a subscriber or
scoreboard holding an analysis imp, taking the expected state with it. Delete the driver's counters
and its `report_phase`. Then have the agent read `is_active`, building the monitor always and the
driver only when active.

## Detection hint

Three checks and one carve-out. Flag a `uvm_error` or `uvm_fatal` on a data value inside a class
extending `uvm_driver`, which a parser finds by walking the inheritance chain. Flag a `uvm_driver`
subclass declaring a `uvm_analysis_port`, since a driver that publishes is a driver that observes.
Flag an agent class whose `build_phase` instantiates no monitor. The carve-out is the one
`agt-single-responsibility` sets out: a check on the protocol the driver is itself executing, a
handshake that never completes or a request it could not send, is visible only from inside the
driving code and is not this smell.
