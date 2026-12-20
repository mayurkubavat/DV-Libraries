---
id: fnd-clipboard-inheritance
kind: smell
name: Clipboard Inheritance
chapter: 5
layer: foundations
se_principles: [duplicated-code, cut-and-paste-programming]
fixes: []
fixed_by: [fnd-compose-over-inherit]
evidence: strong
se_origin: [juergens2009clones, brown1998antipatterns, kapser2008cloning]
dv_known_uses: [timi2015ifpoly, nelson2016patterns]
---
## Symptom

Three things appear together. Sibling subclasses of one base hold overriding methods whose
statements are the same code, differing only in the identifiers around them. A later fix sits in one
of those bodies and not in the other, often with the comment explaining it still attached to the
copy that received it. And the class names concatenate behaviours, `pkt_driver_rate_err` or
`axi_agent_ooo_err`, because the name has to say which combination this class is.

The names are the cheapest signal. A hierarchy whose leaves are spelled as lists of adjectives has
already answered why the code is duplicated: single inheritance carried one behaviour by extension,
so the second arrived by clipboard. This is Duplicated Code in Fowler's catalog
[@fowler2018refactoring], arriving through the hierarchy rather than through free functions.

## Why it happens in DV

SystemVerilog has single inheritance, so a class needing two independent behaviours cannot inherit
both. Rich argued at DVCon in 2010 that single inheritance leaves classes bloated with unrelated
concerns, and that the Adapter and Wrapper workarounds cost indirection [@rich2010multiple].

The factory supplies the second pressure. UVM's documented customization story is to write a
subclass and override the type, so `extends` is the mechanism the methodology teaches and every
tutorial demonstrates. An engineer who needs a variant reaches for it before asking whether the
variant is a kind of driver or a driver that also does something. Nelson calls the result
"unnecessary and gratuitous class hierarchies" [@nelson2016patterns].

The third pressure is economic. Extracting the varying behaviour into its own type touches several
files and changes how the component is built, while copying twenty lines into a new subclass is one
file that compiles immediately. Under a tape-out schedule the copy wins. It is correct on the day it
is written, which is why it survives review, and becomes a defect only when one copy changes.

## Cost

Juergens and colleagues found inconsistent changes to clones frequent, and a measurable share of
them faults [@juergens2009clones]. That is this smell's mechanism exactly: two copies of one rule,
one edit, one copy updated. The AntiPatterns catalog names the general practice Cut-and-Paste
Programming [@brown1998antipatterns]. Timi names the DV form, reporting that protocol variants force
"clipboard-based inheritance" on drivers bound to a single virtual interface [@timi2015ifpoly].

The DV-specific aggravation, this book's reading rather than a published measurement, is that the
copies sit where nothing observes them. A driver's error-injection rule does not fail a test when it
drifts. It changes which stimulus the run produced, so coverage is credited to a scenario the other
copy would not have generated.

Not every copy is this smell. Kapser and Godfrey show that forking a copy for a variant expected to
diverge is reasonable engineering [@kapser2008cloning]. The smell is the copy expected to stay in
step with its sibling, with no mechanism that makes it.

## Worked example

`examples/fnd-compose-over-inherit/before.sv` is the smell in sixty lines. `pkt_driver_rate_err`
extends `pkt_driver_rate` and carries a copy of `pkt_driver_err::drive`, because single inheritance
lets it name only one parent. The copies have already drifted. `pkt_driver_err::drive` increments
its counter before testing it, so packet zero is clean, while the copy tests before it increments
and corrupts it. `after.sv` is the fixed form and the directory's `README.md` narrates the steps.

## Refactoring

Apply `fnd-compose-over-inherit`, Composition over Inheritance, in three steps. Extract the varying
behaviour into a policy interface: an abstract class declaring the one operation the host calls and
nothing else. Move each copied body into a policy class holding that behaviour and its own state,
resolving the drift between the copies and recording in the commit which version won. Make the
component hold a list of handles typed as the abstract base, iterate over it, and let the
environment push the subset each test needs. Four driver classes in the worked example become one
driver, one abstract base and three policies.

## Detection hint

Two signals are mechanical. First, two classes in the same hierarchy sharing a method body above a
size threshold. A Type-1 or Type-2 clone detector over class bodies finds these without
understanding SystemVerilog, and restricting the comparison to siblings matters more than the
threshold. Second, class names carrying two or more behaviour words joined by underscores beneath a
common base, which is a grep over the type names in a package rather than an analysis. A third
signal, for review rather than a script, is the same field declared identically in two siblings,
since a copied method usually brings its state with it.
