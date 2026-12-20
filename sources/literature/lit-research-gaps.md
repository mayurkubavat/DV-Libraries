# Research gaps

This file consolidates the closing "gaps" section of each of the six frozen literature
notes in `research/`, plus a combined table of items that are still `[unverified]`,
`[partial]` or `[index only]` and should be re-checked before the whitepaper cites them.
Each section below is copied verbatim from its source note; a one-line pointer above each
gives the file and line range it came from.

## Practitioner literature note

From `research/dv-patterns-lit-practitioner.md`, lines 333-344.

## Gaps: what nobody has written

1. **A DV-native pattern catalog with named anti-patterns.** Every pattern paper found (Nelson 2016, Tomušilović 2017/2018, Yeluri 2019, Kaunds 2015/2019, Rua' 2023) ports GoF patterns one project at a time. Foster et al. 2016 propose a library format but deliberately span property/emulation patterns and explicitly say testbench-coding patterns were "limited in scope". Nobody has published a catalog whose entries are DV idioms (config object, harness, layering sequencer, policy constraint, reactive sequence, predictor/comparator scoreboard) with forces, consequences and a paired anti-pattern.
2. **Code smells for SystemVerilog/UVM.** No paper or blog uses the term; the closest are Erickson's macro cost table, Litterick's namespace/encapsulation problems, Spear/Edelman's "don't" list, and Timi's "clipboard-based inheritance". No mapping from Fowler/Beck smells (God class, feature envy, shotgun surgery, primitive obsession via stringly-typed config_db, speculative generality) to DV code exists.
3. **Empirical evidence.** Only Sokorac 2016 gives numbers (310 kLOC, extrapolated defect count). No study measures inheritance depth, class size, macro density, or config_db entry counts across real testbenches, and no defect taxonomy for testbench bugs exists.
4. **Composition over inheritance as a stated DV principle.** Argued in three places (Nelson 2016, Timi 2020, Zicha 2017) but never consolidated, and interface-class adoption is still described as low (Sokorac 2016, Goyal & Refice 2024).
5. **Testbench technical debt and refactoring.** Zero DVCon hits. One vendor article (AMIQ EDA 2025) and one legacy-migration case (Verhoorn & Baird 2018). No catalog of testbench refactorings.
6. **Over-generalization / speculative generality in VIP.** Only AMIQ 2022 argues the reuse-vs-freedom tension; no paper on when *not* to parameterize or abstract.
7. **Documentation as a DV practice.** No paper at all; only tool comparisons and forum threads.
8. **SOLID in DV.** Named only on two slide decks (Kaunds 2015, 2019) with no paper text; no worked SV examples of LSP or ISP violations.
9. **Coverage and scoreboard class design** beyond Bromley et al. 2016 and Cummings' 2013 scoreboard paper: no pattern treatment of checker architecture (predictor/comparator, in-order/out-of-order) as reusable patterns with trade-offs.

## Methodology evolution note

From `research/dv-patterns-methodology-evolution.md`, lines 264-286.

## 6. What has NOT yet been imported from SE

Reasoning from the sources above; each item names the DV gap and why the sources support calling it a gap.

1. **Dependency injection proper (constructor/setter injection with an assembler).** Fowler's [3.2] injection forms require the container to push dependencies. UVM's config_db is a string-keyed Service Locator that every component pulls from, which is exactly what makes it "hard to debug" [4.4], [4.5]. No DV framework found here offers a typed assembler or compile-time-checked wiring; pyuvm only simplifies the locator [2.27].

2. **A test-runner/framework split with structured results (xUnit style).** xUnit separates fixtures, runner and machine-readable reports for CI [3.4]. UVM bundles runner (uvm_root), fixture (phases) and reporting into one library, and reporting has duplicate macro/method paths [2.10]. Structured, standardized result output (JUnit XML equivalent) is left to vendors.

3. **Dead-code and duplicate-API removal via semantic versioning.** The BoF [4.9] and Fitzpatrick [2.14] describe users stuck on 1.1d because deprecations were never enforced; Sutherland [2.10] documents redundancy that "is still in the implementations". SE practice of semver plus deprecation windows plus removal has not been applied.

4. **Property-based testing with shrinking.** Constrained random arrived via Vera and e [1.2], [1.4] but no source shows automatic minimization of a failing random seed to a minimal transaction sequence, which is standard in QuickCheck-style SE tools. (No SE citation captured this session; flag for the SE-analogue search rule.)

5. **Static analysis and linting of testbench code as a first-class deliverable.** Erickson [4.1] and Vlang [2.28] argue macros and weak typing hide bugs; Vlang proposes reflection and generative programming instead of macros. No standard lint ruleset for UVM code (equivalent to ESLint/pylint conventions) appears in any source found.

6. **Generics, reflection and metaprogramming replacing macros.** Explicitly the Vlang thesis [2.28] and the reason UVM-SystemC dropped field macros [2.19]; UVM-SV still relies on `uvm_*_utils` and field macros [4.1].

7. **Native async/await concurrency model.** cocotb/pyuvm [2.25]-[2.27] and Verilator's coroutine scheduler [2.30] show simulation processes map cleanly onto coroutines; UVM-SV's phase tasks, fork/join and objections [4.6] are a hand-built equivalent.

8. **Package management and versioned dependency resolution for VIP.** eRM introduced packaging conventions in 2002 [2.1] and OVM's goal was VIP interoperability [2.6], [2.8], but no source shows a manifest/lockfile ecosystem for verification IP; UVM-ML [2.17] solves language interop, not dependency versioning.

9. **Closed-loop generation as methodology rather than tool.** HAVEN [4.10], UVMarvel [4.11] and AgentDV [4.12] all wrap UVM (or bypass it) with template engines, DSLs and coverage feedback loops. None of the Accellera sources [4.9], [2.16] mention this direction, so "generation-friendly UVM" (stable templates, DSL for sequences) is an unclaimed import.

10. **Declarative scenario models inside the testbench.** PSS [2.23], [2.24] imports declarative modelling but as a separate language and toolchain; the sources contain no claim that it replaces UVM sequences, so the sequence layer still lacks a declarative, solver-driven form native to the class library.

## Software-engineering analogues note

From `research/dv-patterns-se-analogues.md`, lines 381-408.

## Ranked list: which SE concepts have the strongest empirical backing and which are contested

Ranking criterion: number and quality of independent studies (controlled experiments, large mining studies, systematic reviews) whose results agree.

### Strong, consistent evidence

1. **Duplicated code causes faults when clones are changed inconsistently** ([38], [37]), with the qualification from [39] that not every clone is harmful.
2. **Size and complexity dominate maintenance effort**; smells and composite indices add little once size is controlled ([32], [33], [84], [82]). Also the best-supported reason to keep components small.
3. **Test smells impair comprehension and correlate with defects** ([46], [47]), confirmed across tools and languages, with the caveat on detector validity in [49].
4. **Deep inheritance hierarchies raise maintenance cost** beyond two or three levels ([18], [19], [17]); composition over inheritance ([1], [21]) is the supported response.
5. **Code smells correlate with change- and fault-proneness at scale** ([30], [31], [34]); the effect is real but smaller than folklore once size is accounted for.
6. **Static analysis and coding standards help only for a minority of rules; false positives determine adoption** ([88], [87], [89], [90]).
7. **Contracts are used widely and are stable** ([110]); property-based testing finds deep bugs in industry ([111], [112], [113]). The DV analogues (assertions, constrained-random) inherit this support.
8. **Documentation issues are dominated by outdated content and missing rationale** ([75], [77]), which supports ADRs and rationale comments over restating code.

### Moderate evidence

- Software reuse improves quality and productivity in industrial programs ([63], [64], [65]) but the cost side is under-reported and architectural mismatch is a real failure mode ([66]).
- Readability metrics correlate with defects ([92]); identifier style has small effects ([93]).
- LLM-generated code is smell-dense and clone-heavy ([118], [121], [125]), though evolution-level effects are unproven ([120]).

### Contested or thin

1. **Design patterns improve maintainability.** The systematic review [4] finds little experimental support; [5] and [6] show pattern-specific gains and losses; [7] and [11] report negative practitioner experience. Recommend patterns conditionally.
2. **SOLID and dependency injection as measurable quality drivers.** One positive experiment on comprehension ([26]); DI use shows no coupling benefit in the wild ([23]) and has its own anti-pattern catalog ([24]); adherence cannot be measured reliably ([27]).
3. **Hexagonal / clean architecture and DDD as validated methods.** Almost no controlled evidence ([100], [103], [104]); DDD's systematic review is case-study level with "over-modelling" as a recurring cost. The same applies to Ousterhout's minimalism ([131]), which has no direct empirical test.

Honourable mention for "contested": the Maintainability Index, which the literature treats as invalid ([82], [83], [84]); the paper should avoid it.

## VIP practices note

From `research/dv-patterns-vip-practices.md`, lines 371-387.

## Improvement opportunities (sourced)

1. **Configuration knob explosion vs typed, validated configuration.** Evidence: Cadence needs a GUI configurator and a language-neutral SOMA file to produce a "debugged configuration file" (C2, C4); Siemens ships a Configurator and an EZ-VIP façade because raw setup is "tedious" (M1, M2); AMD had to write a Ruby generator to keep VIP configuration consistent across parameter sets (D3); Samsung passes one mutable config object to every agent and lets a lower layer write into it (D1); Jalan lists "absence of adequate configurability" as a risk (P1); Janac notes "infinite design variations" (P10). SE analogues: builder pattern with validation at construction, typed configuration schemas with defaults and invariants, immutable config snapshots per phase, and generated docs from the schema.

2. **Extension mechanism sprawl vs a documented extension contract.** Vendors expose callbacks as the main hook (S5, S7, V3, S11), the UVM library's own authors say "do not use callbacks" (D8), the class reference says to offer both callbacks and virtual hooks (D9), factory type overrides are "all or nothing" (D11), and one vendor patented a State-pattern decomposition because both overriding the whole driver and chaining callbacks were too costly (V2, P8). SE analogues: explicit extension-point catalogue (strategy objects per protocol state, event/observer interfaces), stable-vs-internal API annotations, and scoped dependency injection instead of a global factory string table (U9).

3. **Encrypted core vs documented contracts and testable seams.** Encryption is a named debug cost (P2, P4, P9); users cannot patch the simulator-bundled UVM library either and resort to factory-overridden copies (U8); vendors mitigate with source test suites, trace files, spec-referenced messages and protocol analyzers (S1, S4, S9, M1). SE analogues: published interface specifications with contracts (pre/post-conditions, sequence lifetime rules such as the reactive-slave `forever` case in P6), design-by-contract assertions at the API boundary, and structured, schema'd logging as an API.

4. **Versioning vs semantic versioning and deprecation policy.** The UVM library ties deprecation windows to standard editions but ships behaviour changes in point releases (U3), publishes only tarball drops from a private repo (U2), and layers `@uvm-compat`/`@uvm-accellera`/`@uvm-contrib` tiers (U1); VIP vendors compete on "specification currency" (M4), which implies frequent releases, yet no vendor page describes an API compatibility policy, and Truechip's "Release Notes" is the only versioning artefact listed (V1). SE analogues: semantic versioning, explicit public API surface, deprecation warnings with removal dates, changelogs, and compatibility test suites.

5. **Untested library and VIP internals vs unit testing.** The only VIP self-test practice found is back-to-back instantiation, which "does not really verify something" (D15); a library bug was only fixable by subclassing because the method was monolithic and its state `local` (U8); static analysis of the library exists only as a third-party fork that found LRM violations (U11); macro expansion adds 30x code that is never reviewed (U5). SE analogues: unit tests for drivers and monitors (Verification Gentleman's testing_uvm_drivers repos surfaced in search), small methods with injectable collaborators, CI linting (V9).

6. **Multi-language and multi-engine duplication vs single-source generation.** Coverage models are maintained in both e and SystemVerilog (C3, C4); SmartDV emits one VIP for ten methodologies from a compiler (V3, V5) and claims API parity between simulation and emulation (V4); ST split UVCs at the driver boundary for emulation (D5); the transactor standard is dormant (D6). SE analogues: single-source interface definitions with code generation, and a stable internal boundary (transaction-level API) that both simulation and emulation back ends implement.

7. **No shared deliverable schema vs package metadata.** Vendor pages list deliverables ad hoc (V1, V3, S1, M1) and the marketplace has no schema (V11); IP-XACT describes the IP, not the VIP that verifies it (I1). SE analogue: a package manifest (name, version, protocol spec version, supported simulators, API surface, test-suite coverage) comparable to language package metadata.

8. **Library redundancy and missing public/internal boundary.** Two config mechanisms, duplicate reporting APIs, undocumented internal classes (U6); three annotation tiers (U1); compile-time feature flags (U14). SE analogues: API visibility modifiers, a curated public subset ("UVM-light", U6), and runtime feature configuration.

## AI and standards note

From `research/dv-patterns-ai-and-standards.md`, lines 215-235.

## Where current standards and lint stop

What is covered today, by source type:

- **Style guides** (lowRISC DV, Easier UVM, Verification Academy, Edelman/Spear, Cummings) do state structural rules: one agent per interface, config objects instead of scattered config-DB entries, virtual sequences for coordination, factory everywhere, topology mirroring the RTL, SVA via bind. But they are prose. None ships a checker for those rules, Easier UVM's generator only emits compliant boilerplate at project start, and the Verification Academy set has not changed since 2014 and sits behind a login.
- **Testbench linters** (Verissimo, DVT, Euclide) check constructs: a missing super call, a deprecated 1800.2 API, an object built with new instead of create, an unused variable, a copy-pasted block. That is the right level for catching the VerifLLMBench failure modes (missing connect_phase, wrong TLM port type) after the fact, but it says nothing about whether an agent has grown a scoreboard inside it, whether a sequence reaches through the sequencer into the driver, or whether six agents share a base class or six copies.
- **Open lint** (Verible, svlint, slang-tidy) is explicitly style-and-syntax only; Verible's README disclaims semantic analysis, svlint's manual disclaims it, slang-tidy has no class-level checks.
- **RTL lint** (Ascent, VC SpyGlass, Questa Lint, HAL) does not read testbench code at all; its "structural" checks are about nets, clocks and resets.
- **Metrics**: one 2025 DVCon India presentation computes Halstead and McCabe on constraint blocks. No published tool or study measures class coupling, fan-in/fan-out between UVM components, inheritance depth, duplication across agents, or size distribution of sequences and scoreboards in a real testbench.

Structural concerns that nothing checks today (candidate pattern-catalog rules):

1. Component cohesion: an agent, monitor or scoreboard that owns responsibilities belonging to another layer (checking inside a driver, stimulus inside a monitor).
2. Coupling across layers: sequences or tests that reach into component internals, or components that depend on a specific test class.
3. Configuration discipline: individual config-DB scalars instead of config objects (Edelman/Spear quantify the cost) and config objects that are read outside build_phase.
4. Duplication at class level: near-identical agents, drivers or sequences that should share a base class or a parameterised class (GitClear shows this is the fastest-growing defect in AI-assisted code; Verissimo detects only textual copy-paste).
5. Layering of sequences: virtual sequences that bypass the sequencer layer, or "god" sequences that encode the whole test.
6. Interface contracts: virtual-interface handles passed by string paths with wildcards rather than typed config objects, and TLM port type mismatches (VerifLLMBench's most common runtime error).
7. Size and complexity thresholds per component kind (a scoreboard over N lines, a constraint block over a Halstead threshold), which entry 83 starts but no tool ships.
8. Naming-to-structure consistency: names that promise a role the class does not fulfil (an *_agent with no monitor), which style lint cannot see because it checks the name and not the class body.

## Checkers and SVA note

From `research/dv-patterns-checkers-sva.md`, lines 195-229.

## Candidate patterns and anti-patterns for the checking side

Patterns

1. **Bound Checker (bind-file separation).** Assertions live in a separate module bound to the RTL, never edited into it. Sources: 1.1, 1.2; tension with 1.3.
2. **Checker as Reusable Unit.** Package assertions plus modeling code in a `checker` (or, pre-2009, an interface) with inferred clock/reset and property arguments; a pile of properties is not IP. Sources: 1.6, 1.7, 1.8, 2.8.
3. **Assume-Guarantee Interface Contract.** The same property set is `assert` on one side of an interface and `assume` on the other; the SE analogue is design by contract and JML's dual runtime/static use. Sources: 1.8, 2.12, 3.1, 3.2, 3.11.
4. **Sim/Formal/Emulation-Portable Property.** Write properties in the subset that runs in all three engines, with explicit helper logic for the parts that cannot; qualify portability. Sources: 1.9, 1.11, 2.3, 2.5, 2.15, 3.2.
5. **Assertion Unit Test with Vacuity Check.** Every exported property has pass, fail and vacuous-outcome tests; assertion VIP is qualified by consistency proofs and fault injection. Sources: 2.6, 2.7, 2.8, 2.9, 3.3.
6. **Descriptive Assertion Label.** Long labels with an ERR prefix that document intent and are grep-able in logs and waveforms. Source: 1.1.
7. **Separate Protocol-Checker Interface with Config Mirror.** Concurrent assertions in their own interface, enabled and parameterized from the class-based config and phases. Sources: 1.18, 1.16.
8. **Abstract Invariant Checker.** One abstract ordering or arbitration property parameterized over many implementations instead of per-design assertions. Sources: 2.4, 1.17.
9. **Predictor/Comparator Split (REF vs SCB).** The reference model predicts; the scoreboard only queues, tags and compares, in-order or out-of-order. Sources: 4.1, 4.5, 4.4.
10. **Interface-Agnostic Reference Model.** Reference model consumes a generic payload with extensions so it reuses vertically and can be a SystemC executable spec; proxies adapt at each level. Sources: 4.7, 4.6, 4.8.
11. **Scoreboard Extension by Callback/Hook.** Comparison and transformation customizations enter through callbacks, not subclass edits. Sources: 4.9, 4.3.
12. **Coverage Model as Reviewed Spec Artifact.** Coverage designed from features and attributes with a fidelity decision, named instances, explicit cross bins, and peer review; statically checked for unreachable items. Sources: 5.1, 5.2, 5.6, 5.7, 5.11.
13. **Coverage Variant by Configuration.** One coverage model serving block/SoC, sanity/exhaustive, and design versions via intent files or parameters rather than copies. Sources: 5.9, 5.3, 5.5.
14. **Abstract BFM / Dependency-Inverted DUT Boundary.** Testbench depends on an abstract API; the concrete BFM sits with the DUT. Sources: 6.1, 6.2, 6.5.
15. **Interface-Class Role Contract.** Small pure-virtual interface classes for subscriber, serializable, clockable roles and compile-time-checked TLM connections. Sources: 6.6, 6.7, 6.8.
16. **Test-Intent Oracle.** A test declares the assertions it expects to fire so a silently broken test fails like a broken design. Source: 2.10.

Anti-patterns

A. **Assertion restates the RTL.** Source: 1.3, 1.5.
B. **Ignored or never-attempted assertion (vacuous pass, wrong clock, disabled by `$assertoff`).** Sources: 2.1, 2.7, 2.11.
C. **Glitch- and settling-sensitive sampling.** Sources: 1.1, 1.15, 2.1.
D. **Performance-hazard properties (unbounded ranges, global clocking, event storms).** Sources: 2.1, 2.2, 2.3.
E. **Forked vendor library edited in place.** Source: 1.11.
F. **Ad-hoc scoreboard that also models the DUT.** Sources: 4.1, 4.2.
G. **Over-engineered scoreboard framework.** Source: 4.4; counter-evidence 4.1.
H. **Scoreboard kept for portability it never delivers (self-checking sequences may be cheaper).** Source: 4.10.
I. **Un-mergeable covergroup instances and auto-expanded crosses.** Sources: 5.2, 5.8.
J. **Coverage-model rot: items unreachable under current constraints, or model bugs never debugged.** Sources: 5.7, 5.8.
K. **Parameter leakage through parameterized virtual interfaces into every class.** Source: 6.5.
L. **API leakage in untyped TLM connections.** Source: 6.8.

## To verify before citing

Items still marked `[unverified]`, `[partial]` or `[index only]` in the six notes that the
pilot (Tasks 9-13) is most likely to want to cite. Config-db, interface-class and
DUT-connection items are included in addition to the items named in the Task 8 brief.

| source | note and entry | what is unverified |
|---|---|---|
| Cummings, "Creating Useful Coding Guidelines for a Verification Environment", DVCon 2003 | `dv-patterns-lit-practitioner.md` line 185 | Listed on the Sunburst/Paradigm Works index only; PDF is behind a login and was not opened. |
| Cummings, "SystemVerilog Virtual Classes, Methods, Interfaces and Their Use in Verification and UVM", SNUG Silicon Valley 2018 | `dv-patterns-lit-practitioner.md` line 121 | Listed on the Sunburst/Paradigm Works index only; PDF is behind a login and was not opened. |
| Cummings, "13 Reasons Why UVM and OVM Are Hard to Learn", Cliff-Note #4, 2022 | `dv-patterns-lit-practitioner.md` line 188 | Marked `[index only]`; title and year seen in an index listing, not opened. |
| Rich and Erickson, "Using Parameterized Classes and Factories: The Yin and Yang of Object-Oriented Verification" (Mentor Graphics) | `dv-patterns-lit-practitioner.md` line 47 | DVCon year not shown on the Siemens white-paper page that hosts it; year marked `[year unverified]`. |
| Edelman, "Avoiding Configuration Madness the Easy Way" (DVCon, paper 1118) | `dv-patterns-lit-practitioner.md` line 277 | DVCon year not shown on the fetched PDF; marked `[year unverified]`. |
| Timi, "Do You Want Sprinkles With That? - Mixing in Constraints", Verification Gentleman blog, 28 Mar 2015 | `dv-patterns-lit-practitioner.md` line 99 | Listed in the blog's post index; the post itself was not opened. |
| Bromley, "Towards a Practical Design Methodology with SystemVerilog Interfaces and Modports" (Doulos) | `dv-patterns-checkers-sva.md` entry 6.9, line 189 | Marked `[unverified: page returned empty]`; DVCon year not shown, only a Semantic Scholar record was seen. |
| Sprott, "Improve Your SystemVerilog OOP Skills by Learning Principles and Patterns", SNUG 2008 | `dv-patterns-lit-practitioner.md` line 40, cited inside the Foster et al. 2016 entry | Marked `[unverified]`; seen only as a citation inside another paper, not opened directly. |
| Edelman and Hansen, "Go Figure - UVM Configure: The Good, The Bad, The Debug" (Mentor), entry [4.4] | `dv-patterns-methodology-evolution.md` line 209 | **Resolved.** DVCon Europe 2016, confirmed by fetch; cited as `edelman2016cfg` in `paper/refs.bib`. |
| Morris, Bryan, "Lay It On Me: Creating Layered Constraints", DVCon US 2021 | `dv-patterns-lit-practitioner.md` line 114 | Marked `[abstract not extracted]`; cited as `morris2021constraints` in `paper/refs.bib` for existence and title only. |
| Doulos, "Interface Classes in SystemVerilog: When to Use Interfaces, Inheritance or Aggregation", Doulos KnowHow tutorial | `dv-patterns-lit-practitioner.md` line 117 | Undated tutorial; no publication date shown on the page, accessed 2026-09-10. Cited as `doulos_ifclass` in `paper/refs.bib`. |
| Cummings, "SystemVerilog's Virtual World - An Introduction to Virtual Classes, Virtual Methods and Virtual Interface Instances", SNUG Boston 2009 | `dv-patterns-lit-practitioner.md` line 122 | Marked `[index only]`; virtual-interface-instance topic seen in an index listing, not opened. |
