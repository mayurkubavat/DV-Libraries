---
id: agt-single-responsibility
kind: pattern
name: Single-Responsibility Agent
chapter: 7
layer: agents
se_principles: [single-responsibility, separation-of-concerns, cohesion]
fixes: [agt-driver-that-checks]
fixed_by: []
evidence: moderate
se_origin: [martin2002agile, martin2000principles, sjoberg2013smells, olbrich2010god]
dv_known_uses: [litterick2013reuse, baird2016reuse, aynsley2014easier, lowrisc_dvstyle]
example: examples/agt-single-responsibility
---
## Intent

Give each component inside an agent one job: the driver drives, the monitor observes, the checker
checks, the agent composes, and the whole agent can be built without its driver.

## Problem and forces

The first driver written on a project is the only class holding a handle on the pins. It drives the
request, the response comes back on the same wires a line later, and the compare is one `if` away.
Nothing in UVM objects. Four forces make that convenience expensive.

**A driver that checks cannot be left out.** An agent is reused upward by instantiating it passive:
the driver is not built, because something else is driving those pins at the higher level. In
`before.sv` the expected-data queue, the three counters and the `report_phase` that prints them are
fields and methods of `spi_driver`, so not building the driver removes the checking with it, which
is why that agent never reads `is_active`. Litterick organises his reuse guidelines by concern,
with active and passive configuration one of those concerns alongside scoreboards, checks,
coverage, configuration, messages and end-of-test, and reports that "consistent efficient reuse is
simply not being achieved in many companies" [@litterick2013reuse].

**Every new check is another reason to edit the driver.** Fowler's Divergent Change names the shape:
one class changed for several unrelated reasons [@fowler2018refactoring]. A protocol timing fix, a
new data-integrity rule and a new coverage bucket are three unrelated reasons, and in `before.sv`
all three land in `spi_driver`.

**Size is the part of this that is measured.** Sjoberg and colleagues had six developers maintain
four functionally equivalent systems and found the effect of twelve smells on effort small once
file size was controlled, recommending that teams limit size rather than chase smells
[@sjoberg2013smells]. Olbrich and colleagues tracked god classes through three open-source systems
and found they change more and carry more defects in absolute terms, though fewer per line of code,
so the harm is partly a size effect [@olbrich2010god]. Both point the same way here: the gain is
that no one class accumulates the work, not that a named smell is gone.

**The split is cheap in UVM and still not taken.** An analysis port and an imp are two declarations
and one `connect` call, and the methodology ships both. What beats them is availability: on day one
the driver is the only class that exists, and this book's reading is that the checking goes where
the handle already is.

## Structure

Five roles. The **driver** owns the virtual interface, converts one item into pin activity and
returns. It holds no expected value, no counter and no `report_phase`. The **monitor** samples the
same pins, rebuilds a transaction from what it sees, and assigns nothing back to the interface, so
a second instance of it disturbs nothing. The **analysis port** on the monitor is the one
publication point, one-to-many, so a subscriber is added without editing the monitor. The
**checker** is a component outside the agent holding an analysis imp; its `write` method is the
whole check and it runs on whatever publishes the item type. The **agent** composes: it builds the
monitor unconditionally and the driver only when `is_active` is `UVM_ACTIVE`; the sequencer,
omitted here, belongs beside it.

```systemverilog
class spi_agent extends uvm_agent;
  spi_driver drv; spi_monitor mon;
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    mon = spi_monitor::type_id::create("mon", this);
    if (is_active == UVM_ACTIVE) drv = spi_driver::type_id::create("drv", this);
  endfunction
endclass
```

The agent's `build_phase` is the whole pattern. Everything else follows from where the check was
put.

## Worked example

`examples/agt-single-responsibility` holds the pair. In `before.sv`, `spi_driver` defines four
methods beyond its constructor and `build_phase`: `drive` shifts a byte onto the pins, `check`
compares the read-back against an expected queue the driver fills itself and raises `uvm_error` on
a mismatch, `count` tallies reads, writes and mismatches into three fields, and `report_phase`
prints the tally. The agent builds that driver and nothing else.

`after.sv` applies the four steps the directory's `README.md` narrates. Observation moves into
`spi_monitor`, which reads the interface, rebuilds the transfer and publishes it on a
`uvm_analysis_port#(spi_item)`. The compare moves into `spi_scoreboard`, a `uvm_component` whose
`uvm_analysis_imp#(spi_item, spi_scoreboard)` calls its `write` method. The counters and the
`report_phase` are deleted outright, and the agent reads `is_active`.

`spi_driver` goes from four methods to one and from 45 lines to 16, and the file goes from three
classes to five. The stub's `uvm_analysis_port` has no `connect` method, so `after.sv` names
`mon.ap.connect(sb.imp)` in a comment and demonstrates publication through `ap.write(it)`, which is
the half that compiles.

## Consequences

The agent becomes reusable passively, which is the gain the reuse literature is about: Baird and
Oden write that "in reality, UVM reuse has been limited" and present a methodology for component
reuse across testbenches and from block to chip [@baird2016reuse], and Litterick's guidelines treat
active and passive configuration as a concern to design for rather than discover
[@litterick2013reuse]. In `after.sv` that reuse is one assignment to `is_active`.

The check also becomes reachable without the rest of the testbench: `spi_scoreboard.write` takes a
`spi_item`, so exercising it means calling one function with two items, no driver and no pin
activity. And because the monitor publishes rather than calls, a coverage
collector is added by subscribing, with no edit to the driver or the monitor.

The costs are real. Three classes become five, and one analysis connection is made and maintained
per subscriber. The monitor also duplicates the driver's knowledge of the wire format, so a
protocol change edits two classes instead of one. That duplication is the price of an independent
observer and the reason the observer is worth having, since a checker fed by the driver's own view
cannot catch the driver being wrong.

## When not to use it

A throwaway block bench for a two-signal interface does not earn it. If the monitor would sample
the same two wires the driver just set and reconstruct nothing the driver did not already know, the
second class buys an observer with no independence and costs the maintenance of a second protocol
decoder.

Protocol self-checks that only the driver can see stay in the driver. A handshake that never
completes, or a request the driver was told to send but could not, is visible mid-transaction from
inside the driving code and belongs in a driver `uvm_error`. The rule this entry draws is the one
the detection hint in `agt-driver-that-checks` uses: a check on the protocol the driver is
executing stays, and a check on data values against an expectation the driver assembled moves out.

A reactive slave is the third case. Where the agent's response depends on what it observes, the
driver must observe, and the monitor-in-the-driver is legitimate. The recommendation there is that
the sampling code be a shared helper both the responder and the monitor call, so the two views
cannot drift apart.

## Smell it prevents

`agt-driver-that-checks`, Driver That Checks: a driver that compares data, counts what it saw or
reports at the end of the test, in an agent that consequently has no monitor and cannot be built
passively. Moving observation into a monitor and the compare into a subscriber removes every
reason the driver had to hold that code.

## Known uses

No DV source surveyed states this pattern in the form "the driver does not check", so the entry
argues it from the reuse literature and the guideline sets rather than reporting it. Litterick is
the closest: his guidelines are organised by concern, and separating active from passive
configuration, scoreboards, checks and coverage is the decomposition this pattern enforces in code
[@litterick2013reuse]. Baird and Oden supply the problem it answers, block-to-chip component reuse
that UVM alone has not delivered [@baird2016reuse]. Easier UVM is a prescriptive, vendor-neutral
guideline set in eighteen categories, structure and components among them [@aynsley2014easier], and
the research note on standards and lint records "one agent per interface" among the structural
rules such guides state; that is the note's own summary rather than rule text quoted from the
paper. The lowRISC guide is the one open-source, actively maintained and project-enforced set, and
it puts protocol assertions in modules bound to the DUT [@lowrisc_dvstyle]; reading that placement
as the same instinct, checking outside the component that drives, is this book's inference and not
the guide's argument.

## SE origin and evidence

The origin is the Single Responsibility Principle. Martin's 2000 white paper is the first collected
statement of the five principles, SRP among them, alongside the design-rot symptoms
[@martin2000principles], and the 2002 book gives each principle a chapter [@martin2002agile]. The
supporting measurements are about size rather than about the principle: Sjoberg and colleagues on
smells and effort [@sjoberg2013smells] and Olbrich and colleagues on god classes
[@olbrich2010god].

Evidence tier: **moderate**, with the two halves graded differently. What the smell side removes
sits in the strong band of the ranked list in the research notes: item 2, size and complexity
dominate maintenance effort and are the best-supported reason to keep components small, and item 5,
smells correlate with change- and fault-proneness at scale with an effect smaller than folklore
once size is accounted for. The prescription is weaker. SOLID as a measurable quality driver sits
in contested item 2 of the same list, on one positive comprehension experiment against a study
finding no coupling benefit in the wild and a finding that adherence cannot be measured reliably.
The tier follows the principle the pattern applies rather than the well-supported smell it removes,
which rules out strong. It is moderate rather than contested because the move made here, cutting a
class that had grown four jobs down to one, is what the strong item supports directly rather than
the general SOLID claim the contested item disputes; treating the two as separable is this book's
reading. Neither band measured a UVM agent, or any verification code at all.
