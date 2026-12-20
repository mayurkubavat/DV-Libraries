---
id: agt-passive-monitor
kind: pattern
name: Passive Monitor
chapter: 7
layer: agents
se_principles: [observer, command-query-separation, separation-of-concerns]
fixes: [agt-monitor-that-drives]
fixed_by: []
evidence: moderate
se_origin: [gamma1994, meyer1997oosc, vokac2004patterns]
dv_known_uses: [litterick2013reuse, aynsley2014easier, lowrisc_dvstyle, sokorac2016ifclass]
example: examples/agt-passive-monitor
---
## Intent

A monitor observes and publishes. It drives no signal and mutates no state another component owns,
so any number of instances can watch the same bus and none of them changes it.

## Problem and forces

The rule sounds obvious until the protocol is reactive. On a bus where the agent must answer what
it sees, the class that decoded the request is holding the information the answer needs, and the
answer is one assignment away. Four forces push the assignment into the monitor.

**The response is a line from the observation.** In `before.sv` the monitor has matched the address
against the configured one and is standing at the right clock edge. Pulling `ack_n` low there costs
one statement. Routing the decoded item to another component and having that component
resynchronise to the bus costs a class, a port, a connection and a decision about where the answer
lives. On the day the protocol is brought up, only one of those is affordable.

**A monitor with side effects cannot be duplicated.** This is the force that makes the shortcut
expensive later, and it is the one the reuse literature speaks to. Litterick organises his reuse
guidelines by concern, with active and passive configuration one of those concerns alongside
scoreboards, checks, coverage, configuration, messages and end-of-test, and reports that
"consistent efficient reuse is simply not being achieved in many companies" [@litterick2013reuse].
A block-level agent is carried to the SoC by instantiating it passive beside whatever already
drives the pins. A monitor that answers the bus has nothing passive about it, so the instance that
was supposed to observe competes with the real responder instead. The concrete failure, two
monitors both pulling `ack_n` low on one address phase, is this book's example rather than a case
Litterick measures.

**The shared flag looks cheaper than a port.** The second side effect in `before.sv` is quieter
than the first: the monitor sets `i2c_cfg.ready`, and the driver waits on it. Nothing in the driver
says who writes that field, and nothing in the monitor says who reads it, so the two classes are
coupled through an object that belongs to neither.

**The Observer form is already in the box, and it is still not taken.** UVM ships the analysis port
and the analysis imp, which are Observer [@gamma1994] with the subject and the observer named after
the thing they carry. Sokorac reports four uses of SystemVerilog interface classes on an ARM
Cortex-A testbench, the first of them a subscriber pattern for message passing, and notes that UVM
predates interface classes so adoption of that form is low [@sokorac2016ifclass]. The mechanism is
available in two spellings and the shortcut is still taken, because on day one the monitor is the
only class that has decoded anything.

## Structure

Four roles and one prohibition. The **monitor** owns a virtual interface handle and reads it. It
holds no handle on a configuration object and makes no assignment to the interface, so a second
instance of it is inert. Its **analysis port** is the single way information leaves the class, and
it is one-to-many, so an observer is added without editing the monitor. The **responder** is a
subscriber with pins: a component holding an analysis imp whose `write` records what was observed
and a `run_phase` that drives the answer. The **agent** composes the two, builds the responder only
when active, and makes the connection. The prohibition is what the monitor may not do: assign to
the interface, or write a field of an object it shares with another component.

```systemverilog
class i2c_agent extends uvm_agent;
  i2c_monitor mon; i2c_responder rsp;
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    mon = i2c_monitor::type_id::create("mon", this);
    if (is_active == UVM_ACTIVE) rsp = i2c_responder::type_id::create("rsp", this);
  endfunction
  function void connect_phase(uvm_phase phase);
    if (is_active == UVM_ACTIVE) mon.ap.connect(rsp.imp);
  endfunction
endclass
```

The monitor outside the `is_active` branch and the responder inside it is the whole pattern.

## Worked example

`examples/agt-passive-monitor` holds the pair. In `before.sv`, `i2c_monitor` decodes the address
phase, publishes an `i2c_item` on its analysis port, and then makes three assignments to state it
does not own: `vif.ack_n <= 1'b0`, `vif.ack_n <= 1'b1` and `cfg.ready = 1'b1`. Two reach a pin and
the third a configuration object that `i2c_driver` waits on. The agent builds the monitor and the
driver and never reads `is_active`.

`after.sv` applies the five steps the directory's `README.md` narrates. The pin writes move into
`i2c_responder`, a `uvm_driver#(i2c_item)` holding a `uvm_analysis_imp#(i2c_item, i2c_responder)`;
its `write` sets a flag and its `run_phase` drives `ack_n` and the data byte. The shared flag
becomes that class's own `addressed` field and `i2c_cfg` disappears. The agent connects
`mon.ap` to `rsp.imp` in `connect_phase`. `i2c_env` then builds a second `i2c_agent` and sets it
passive, which puts a second `i2c_monitor` on the same pins with no responder behind it.

The monitor goes from three assignments outside itself to none. Both sides hold five classes,
because the responder takes the driver's place rather than being added beside it.

## Consequences

The second observer becomes free, which is the gain the example is built to show: `soc_agt` samples
every pin the block-level monitor samples and assigns to none of them, so the bus is answered once.
That is what makes the agent reusable upward, and active and passive configuration is one of the
concerns Litterick's reuse guidelines list [@litterick2013reuse].

The address match becomes reachable without pins. `i2c_responder.write` takes an `i2c_item` and
sets `addressed`, so exercising that decision is one function call with one object. Driving the
answer still needs the interface, in `run_phase`.

The costs are real, and two are specific. One analysis connection is made and maintained per
subscriber, and one that is not made fails silently rather than at compile time. More importantly,
the responder can act no earlier than the point at which the monitor publishes: in `after.sv` the
monitor publishes as soon as the R/W bit is in, and the responder answers on the same `scl` edge
the old monitor used, because `write` is a function call and costs no simulation time. Move the
publication point later and the response moves with it. The class count is unchanged here only
because the driver was already reactive; an agent with a sequence-driven driver keeps that driver
and gains the responder as an extra class.

## When not to use it

A reactive slave whose answer must be cycle-accurate to the request does not go through the port.
If the response is due before the monitor can finish decoding and publish, the responder samples
the pins itself and reconstructs what it needs. The pattern still holds, because the monitor is
still passive and still publishes for everyone else; the shortcut is inside the responder, and the
price is a second decoder that can drift from the monitor's.

A bench with no reactive side has nothing to split. Where the agent only watches and checks, the
monitor already drives nothing, and adding a responder to satisfy the shape would add a class with
no work in it.

## Smell it prevents

`agt-monitor-that-drives`, Monitor That Drives: a monitor that assigns to an interface signal or
writes a field of a shared configuration object, so the agent has no passive instance and a second
copy of the monitor answers the bus a second time. Moving the writes into a subscriber removes both
effects at once, because what is left in the monitor is a query.

## Known uses

Easier UVM is the closest thing to a published statement of this rule. The research note on
standards and lint records "one agent per interface with a passive monitor" and "agents containing
only sequencer/driver/monitor" among the structural rules of the guidelines document
[@aynsley2014easier]; that is the note's summary of the guideline set rather than rule text quoted
from the DVCon paper. Litterick supplies the reason the rule pays, in the form of reuse guidelines
organised by concern with active and passive configuration among them [@litterick2013reuse].
Sokorac reports the Observer shape in production DV, as a subscriber pattern built from interface
classes on an ARM Cortex-A testbench [@sokorac2016ifclass]. The lowRISC guide is the one
open-source, actively maintained and project-enforced set, and the note records it for the agent
and env file and directory layout that gives the monitor its own home and for binding assertions to
the DUT rather than instantiating them [@lowrisc_dvstyle]; the note records no monitor-passivity
rule in it, so the guide supports the decomposition and not this entry's prohibition.

## SE origin and evidence

The origin is Observer [@gamma1994], which defines a one-to-many dependency so that when one object
changes state its dependents are notified; UVM's analysis port and analysis imp are that pattern
with DV names. The prohibition is command-query separation, which holds that a query returns a
result and changes nothing, so that asking a question twice is safe. The principle is Meyer's and
appears in the same book the research note records for the Open-Closed Principle
[@meyer1997oosc]; the note records that book for the Open-Closed Principle only, so naming it as
the source of command-query separation is this book's own attribution.

Evidence tier: **moderate**. The ranked list in the research notes puts design patterns as a
maintainability intervention in contested item 1, on a systematic review finding little
experimental support and replications showing gains and losses that are pattern-specific. What
lifts this entry is which pattern it applies. That review names Observer among the few patterns
with any experimental support at all [@zhang2012patterns], and the replication that found Visitor
harmful to comprehension found Observer helpful [@vokac2004patterns]. So the specific pattern used
here is on the better side of a contested body of evidence, which rules out contested without
reaching strong. The DV half is weaker still: the reuse cost the pattern avoids is documented as a
practitioner concern rather than measured [@litterick2013reuse], and no study cited here measured a
UVM monitor.
