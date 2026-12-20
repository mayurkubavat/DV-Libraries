# DV practitioner literature on software-engineering practice in SystemVerilog/UVM testbenches

Compiled 2026-09-10. Method: web search (WebSearch, ~50 queries) plus direct fetches of the DVCon Proceedings Archive (dvcon-proceedings.org, including its site search for "design patterns", "reuse", "guidelines", "polymorphism", "inheritance", "interface classes", "callbacks", "macros", "configuration database", "parameterized", "sequence layering", "pitfalls", "anti-pattern", "refactoring", "technical debt", "maintainability", "software engineering", "documentation", "unit testing", "SVUnit"), the Verification Academy cookbook, Doulos Easier UVM pages, the Verification Gentleman blog index, AMIQ Consulting, Verilab, Siemens Verification Horizons blog, the Sunburst Design paper list (now hosted at paradigm-works.com), lowRISC style guides, and GitHub. Where a PDF was fetched, its first pages were text-extracted locally to confirm title, authors, affiliation and abstract. Entries marked [unverified] were seen only in a listing or search snippet and not opened. SNUG papers are mostly behind Synopsys/SolvNet or vendor logins, so SNUG coverage is limited to what Verilab and Sunburst republish. Coverage of DVCon India/China is limited to what the Accellera archive indexes. This is not a systematic review; it is a targeted sweep for prior art the whitepaper must cite.

Entry format: **Title** — Authors (Affiliation). Venue, year. URL. Summary. *Catalog relevance:* one line.

---

## 1. Design patterns in SystemVerilog/UVM

**Design Patterns by Example for SystemVerilog Verification Environments Enabled by SystemVerilog 1800-2012** — Eldon Nelson (Intel). DVCon US 2016 (paper + presentation). https://dvcon-proceedings.org/wp-content/uploads/design-patterns-by-example-for-systemverilog-verification-environments-enabled-by-systemverilog-1800-2012.pdf
Ports five "Head First Design Patterns" Java examples to SystemVerilog 2012 (Strategy via interface classes/`implements`, Decorator, and others), argues that composition was impractical before SV-2012 and that without it teams build "unnecessary and gratuitous class hierarchies". States explicitly that the UVM factory conforms to the GoF Factory pattern and that analysis ports resemble Observer. Sections: Composition with SystemVerilog; Decorator pattern; Summary; Future work.
*Catalog relevance:* the closest prior "patterns in SV" paper; cite for composition-over-inheritance and the SV-2012 enabler argument. Does not cover anti-patterns or UVM-specific idioms beyond factory/observer.

**UVM Verification Environment Based on Software Design Patterns** — Darko M. Tomušilović, Hagai J. Arbel (Vtool). DVCon US 2018 (paper + presentation). https://dvcon-proceedings.org/wp-content/uploads/uvm-verification-environment-based-on-software-design-patterns.pdf
Implements Memento, Chain of Responsibility, Decorator, Strategy, Singleton, Template Method, Iterator, plus Factory, Observer, State, Mediator and Visitor in a UVM environment, each tied to modelling a feature of the DUT; claims patterns with UML diagrams make the code more readable and easier to document.
*Catalog relevance:* broadest pattern-by-pattern demonstration in UVM; the whitepaper should cite rather than re-derive these implementations.

**Modelling Finite-State Machines in the Verification Environment using Software Design Patterns** — Darko M. Tomušilović, Mihajlo Z. Minović (Veriest Vtool). DVCon Europe 2017. https://dvcon-proceedings.org/wp-content/uploads/modelling-finite-state-machines-in-the-verification-environment-using-software-design-patterns-paper.pdf
Uses State, Singleton, Mediator and Template Method to model FSMs on both the stimulus side and the checking/coverage side; claims better maintainability by localizing changes when states are added.
*Catalog relevance:* worked example of State pattern in a scoreboard/reference model.

**Using Software Design Patterns in Testbench Development for a Multi-layer Protocol** — Pavan Yeluri, Ranjith Nair (NVIDIA Hyderabad). DVCon India 2019. https://dvcon-proceedings.org/wp-content/uploads/using-software-design-patterns-in-testbench-development-for-a-multi-layer-protocol.pdf
Applies GoF patterns to a configurable MIPI DSI (D-PHY/C-PHY) testbench; the introduction states that "verification engineers do not do a good job of recording experience in testbench design for others to re-use" and that testbench quality is "vulnerable to the expertise of the coder". Cites Tomušilović 2018.
*Catalog relevance:* independent practitioner statement of the whitepaper's thesis (missing recorded practice); cite it.

**Verification of an AXI Cache Controller with a Multi-thread Approach Based on OOP Design Patterns** — Francesco Rua' (STMicroelectronics), Péter Sági (Veriest). DVCon Europe 2023. https://dvcon-proceedings.org/wp-content/uploads/89379.pdf
Testbench for a pipelined cache controller built on "well-known OOP design patterns", point-to-point scoreboards and multithreading, with the stated goals of minimum maintenance effort and minimum dependency on DUT microarchitecture.
*Catalog relevance:* recent case study; shows patterns still being re-introduced ad hoc per project.

**Applying Design Patterns to Accelerate Development of Reusable, Configurable and Portable UVCs** — Paul Kaunds (EnSilica). DVCon Europe 2015 (presentation only). https://dvcon-proceedings.org/wp-content/uploads/applying-design-patterns-to-accelerate-development-of-reusable-configurable-and-portable-uvcs.pdf
Slide deck covering pattern history, GoF categories, OOP principles (OCP, LSP, DIP, "favor composition over inheritance"), Strategy, Abstract Factory, Composite, and one slide on anti-patterns, applied to UVC development.
*Catalog relevance:* earliest DVCon deck that explicitly names SOLID-style principles and anti-patterns for UVM; no paper text, so cite as a presentation.

**Applying Design Patterns to Maximize Verification Reuse at Block, Subsystem and System-on-Chip Level** — Paul Kaunds, Revati Bothe, Jesvin Johnson. DVCon Europe 2019 (presentation). https://dvcon-proceedings.org/wp-content/uploads/applying-design-patterns-to-maximize-verification-reuse-at-block-subsystem-and-system-on-chip-level-presentation.pdf
Agenda covers SOLID (all five principles named), Factory/Observer/Singleton, "Design Pattern & UVM", and metric-driven verification at block/subsystem/SoC level.
*Catalog relevance:* the only DVCon item found that lists all five SOLID principles for DV; slides only.

**Verification Patterns – Taking Reuse to the Next Level** — Harry Foster, Michael Horn, Bob Oden, Pradeep Salla, Hans van der Schoot (Mentor Graphics). DVCon US 2016. https://dvcon-proceedings.org/wp-content/uploads/verification-patterns-taking-reuse-to-the-next-level.pdf
Proposes a categorized, searchable "verification pattern library" spanning specification patterns (property/assertion) and implementation patterns (UVM, emulation), with a documentation template modelled on Alexander/GoF/POSA. States that prior DV pattern work "has been limited in scope by focusing predominantly on the coding aspect of simulation testbenches" and that patterns are scattered across conference papers and hard to find. References J. Sprott (2008) "Improve Your SystemVerilog OOP Skills by Learning Principles and Patterns" (SNUG) [unverified] and a "Verification Academy Patterns Library".
*Catalog relevance:* the nearest thing to an existing catalog proposal; the whitepaper must position itself against it (Foster et al. go broad across engines; a DV-code-level pattern/anti-pattern catalog is what they explicitly leave out).

**Design patterns in SystemVerilog OOP for UVM verification** — Dave Rich (Mentor Graphics consulting). EDN, 24 Jan 2019 (part 3 of a series; parts 1-2: "A short course on SystemVerilog classes for UVM verification", "Inheritance and polymorphism of SystemVerilog OOP for UVM verification", 21 Dec 2018). https://www.edn.com/design-patterns-in-systemverilog-oop-for-uvm-verification/ and https://www.edn.com/inheritance-and-polymorphism-of-systemverilog-oop-for-uvm-verification/
Explains Singleton (local constructor + static accessor) and Factory (proxy classes, registration) as the two patterns underpinning UVM, often combined with parameterized classes.
*Catalog relevance:* canonical short explanation of why UVM's factory is a pattern instance; cite for Singleton/Factory.

**Using Parameterized Classes and Factories: The Yin and Yang of Object-Oriented Verification** — Dave Rich, Adam Erickson (Mentor Graphics). DVCon (year not shown on the sources found; Siemens white paper). https://resources.sw.siemens.com/en-US/white-paper-using-parameterized-classes-and-factories-the-yin-and-yang-of-object/ [year unverified]
Explains parameterized classes as compile-time polymorphism and the factory as run-time polymorphism, including type-compatibility pitfalls when assigning handles of parameterized classes.
*Catalog relevance:* source for the "static vs dynamic polymorphism" distinction the catalog should reuse.

**A Reusability Combat in UVM: Callbacks vs Factory** — Deepak Kumar EV, Vikas Billa, Satish Dadi, Ranganath Kempanahally. DVCon India 2015 (poster). https://dvcon-proceedings.org/document/a-reusability-combat-in-uvm-callbacks-vs-factory-poster/
Compares the two extension mechanisms: callbacks add behaviour to existing logic, factory substitutes types before build; recommends VIP authors expose virtual hooks so users can choose either.
*Catalog relevance:* direct prior discussion of Decorator/Hook (callbacks) vs Factory override trade-off.

**A SystemVerilog Framework for Easy Method Advice in Object-oriented Test Benches** — Eric Ohana (ARM). DVCon US 2013. https://dvcon-proceedings.org/wp-content/uploads/a-systemverilog-framework-for-easy-method-advice-in-object-oriented-test-benches.pdf
Implements aspect-oriented "advice" (before/after join points) on class methods in SystemVerilog as an alternative to inheritance-based overriding.
*Catalog relevance:* prior art for a Decorator/Interceptor-style pattern in SV; useful contrast with `e` AOP.

**Keeping Your Sequences Relevant** — Nicholas Zicha, Eric Combes (Accedian Networks). DVCon US 2017. https://dvcon-proceedings.org/wp-content/uploads/keeping-your-sequences-relevant.pdf
Uses the UVM sequence relevance API together with mixins and the Visitor pattern, "prioritizing composition rather than strict inheritance", to add rate control to packet sequences without modifying them.
*Catalog relevance:* Visitor + mixin applied to sequences; cite as prior Visitor usage.

**What Does the Sequence Say? Powering Productivity with Polymorphism** — Rich Edelman (Siemens EDA). DVCon US 2022. https://dvcon-proceedings.org/wp-content/uploads/What-Does-the-Sequence-Say-Powering-Productivity-with-Polymorphism-2.pdf
Shows adding new transactions and sequences to an existing testbench purely by factory overrides and virtual methods, "not changing any existing code".
*Catalog relevance:* practical Open/Closed principle demonstration for sequences.

**Rockin' the Polymorphism for an Elegant UVM Testbench Architecture for a Scalable, Highly Configurable, Extensible DUT** — Mike Baird (Willamette HDL), Frank Verhoorn (Northwest Logic). DVCon US 2018 (paper + poster). https://dvcon-proceedings.org/wp-content/uploads/rockin-the-polymorphism-for-an-elegant-uvm-testbench-architecture-for-a-scalable-highly-configurable-extensible-dut.pdf [abstract not extracted; title and metadata verified]
*Catalog relevance:* polymorphism-driven architecture for configurable DUTs.

**Leveraging Interface Classes to Improve UVM TLM** — N. Goyal, J. Refice (NVIDIA). DVCon US 2024. https://dvcon-proceedings.org/wp-content/uploads/1103.pdf
Argues UVM TLM is a "weak imitation of SystemC's TLM" forced by SV-2009 limits: no compile-time port/interface compatibility checks and API leakage (e.g. `peek` on an analysis port). Redefines TLM 1 with interface classes so errors surface at compile time.
*Catalog relevance:* strong evidence that UVM's own library carries pre-2012 OOP debt; supports "interface classes as the missing abstraction" section.

**UVM Factory Revealed, Part 1 / Part 2** — Verification Horizons blog (Siemens), 20 and 25 Jan 2023. https://blogs.sw.siemens.com/verificationhorizons/2023/01/20/uvm-factory-revealed-part-1/
Explains factory create/override as polymorphism with virtual-method "hooks".
*Catalog relevance:* vendor-blog restatement; cite Rich 2019 in preference.

**The OVM/UVM Factory & Factory Overrides: How They Work, Why They Are Important** — Clifford E. Cummings (Sunburst Design). SNUG Silicon Valley 2012. http://www.sunburst-design.com/papers/CummingsSNUG2012SV_UVM_Factories.pdf [listed on the Sunburst/Paradigm Works paper index; PDF not opened]
*Catalog relevance:* standard reference for factory mechanics.

**Advanced UVM** — Brian Hunter (Cavium), with Janick Bergeron. Self-published, 2015; 2nd edition with code on GitHub (github.com/advanced-uvm). https://www.linkedin.com/pulse/advanced-uvm-brian-hunter
Includes 29 pages of company-proven UVM coding guidelines, recipes, and advanced techniques such as the "chained sequencer".
*Catalog relevance:* one of the few book-length guideline sets from a production team; content is not free online, so cite by chapter only if the user owns a copy.

## 2. OOP in SystemVerilog: inheritance, composition, interface classes, parameterization, abstraction

**SystemVerilog Interface Classes – More Useful Than You Thought** — Stan Sokorac (ARM Austin). DVCon US 2016 (paper + presentation). https://dvcon-proceedings.org/wp-content/uploads/systemverilog-interface-classes-more-useful-than-you-thought.pdf
Notes that interface classes "have seen little adoption in the verification community" because OVM/VMM/UVM predate SV-2012 and "worked around the lack of interfaces through macros and other design patterns". Four use cases from Cortex-A CPU verification: Observer/subscriber, pseudo-multiple-inheritance, data serialization, object clocking.
*Catalog relevance:* cite for Observer via interface classes and for the adoption-lag claim.

**The Problems with Lack of Multiple Inheritance in SystemVerilog and a Solution** — David Rich (Mentor). DVCon US 2010. https://dvcon-proceedings.org/wp-content/uploads/the-problems-with-lack-of-multiple-inheritance-in-systemverilog-and-a-solution.pdf
Shows that single inheritance makes classes "bloated" with unrelated concerns, that the Adapter/Wrapper pattern used in OVM TLM adds indirection and cost, and proposes "class interfaces" (what became SV-2012 interface classes).
*Catalog relevance:* origin of interface classes; use for the "God class / bloated component" smell.

**Fake It 'til You Make It – Emulating Multiple Inheritance in SystemVerilog** — Tudor Timi. Verification Gentleman blog, 3 Sep 2014. https://blog.verificationgentleman.com/2014/09/03/emulating-multiple-inheritance-in-system-verilog.html
Mixins via parameterized classes (base class as type parameter) to reuse code across parallel hierarchies; warns against preprocessor-based alternatives.
*Catalog relevance:* the standard DV mixin idiom.

**Do You Want Sprinkles With That? – Mixing in Constraints** — Tudor Timi. Verification Gentleman blog, 28 Mar 2015. https://blog.verificationgentleman.com/2015/03/28/mixing-in-constraints.html [listed in blog index; not opened]

**Favor Composition Over Inheritance – Even for Constraints** — Tudor Timi. Verification Gentleman blog, 29 Mar 2020. https://blog.verificationgentleman.com/2020/03/29/composition-for-constraints.html
Argues mixin-based constraint layering suffers from name collisions, unreadable chains and type explosion; proposes constraint "policy" objects composed into instances. Does not cite GoF by name.
*Catalog relevance:* DV-native Strategy/Policy pattern for constraints; direct support for composition-over-inheritance.

**On SystemVerilog Interface Polymorphism and Extensibility** — Tudor Timi. Verification Gentleman blog, 31 Aug 2015. https://blog.verificationgentleman.com/2015/08/31/sv-if-polymorphism-extensibility.html
Virtual interfaces couple drivers to one interface; protocol variants force "clipboard-based inheritance". Proposes an abstract proxy (accessor methods) so variants implement one abstract API.
*Catalog relevance:* Proxy/Bridge pattern for the DUT connection; names copy-paste inheritance as a smell.

**Registering Abstract Classes with the UVM Factory** — Tudor Timi. Verification Gentleman blog, 14 Feb 2016. https://blog.verificationgentleman.com/2016/02/14/abstract-classes-uvm-factory.html [index only]
**Rambling About UVM Factory Overrides – Per Type / Per Instance** — Tudor Timi, 15 and 26 Jul 2015. [index only]
**SystemVerilog 2012 Has Even More 'Class'** — Tudor Timi, 24 Aug 2014. [index only]
**Creating UVM Tests Dynamically** — Tudor Timi, 8 Jan 2023. https://blog.verificationgentleman.com/2023/01/08/creating-uvm-tests-dynamically.html [index only; notes UVM tests are boilerplate-heavy]

**Lay It On Me: Creating Layered Constraints** — Bryan Morris (Ciena). DVCon US 2021. https://dvcon-proceedings.org/wp-content/uploads/lay-it-on-me-creating-layered-constraints.pdf [abstract not extracted]
*Catalog relevance:* alternative to Timi's constraint policies.

**Interface Classes in SystemVerilog / When to Use Interfaces, Inheritance or Aggregation** — Doulos KnowHow tutorial (undated). https://www.doulos.com/knowhow/systemverilog/systemverilog-tutorials/systemverilog-classes-tutorial/interface-classes-in-systemverilog/
Rule of thumb: "is-a implies inheritance; can-do implies interface; has implies aggregation".
*Catalog relevance:* concise decision rule to reuse verbatim with attribution.

**SystemVerilog Virtual Classes, Methods, Interfaces and Their Use in Verification and UVM** — Clifford E. Cummings. SNUG Silicon Valley 2018. [listed on Sunburst/Paradigm Works index; PDF behind login, unverified]
**SystemVerilog's Virtual World – An Introduction to Virtual Classes, Virtual Methods and Virtual Interface Instances** — Cummings. SNUG Boston 2009. [index only]
**Why Use Classes to Represent UVM Transactions?** — Cummings, Cliff-Note #5, 2015. [index only]
*Catalog relevance:* abstraction/polymorphism tutorials from the most-cited SV trainer.

**Working within the Parameters that SystemVerilog Has Constrained Us To** — Salman Tanvir, David Crutchfield, Markus Brosch (Infineon). DVCon US 2024. https://dvcon-proceedings.org/wp-content/uploads/1087.pdf
Parameter handling on the class side is complex; catalogues workarounds for parameterized interfaces and classes.
**Parameterize Like a Pro: Handling Parameterized RTL in Your UVM Testbench** — Jeff Montesano (Verilab). DVCon US 2020. https://dvcon-proceedings.org/wp-content/uploads/parameterize-like-a-pro-handling-parameterized-rtl-in-your-uvm-testbench-.pdf [abstract not extracted]
**Deploying Parameterized Interface with UVM** — Wayne Yun, Shihua Zhang (AMD). DVCon US 2013. https://dvcon-proceedings.org/wp-content/uploads/deploying-parameterized-interface-with-uvm.pdf
**Highly Configurable UVM Environment for Parameterized IP Verification** — HongLiang Liu, Karl Whiting. DVCon US 2015. https://dvcon-proceedings.org/wp-content/uploads/highly-configurable-uvm-environment-for-parameterized-ip-verification.pdf
*Catalog relevance (all four):* the parameterized-class/interface problem is well trodden; the catalog should reference, not re-solve, it.

**Using SystemVerilog Packages in Real Verification Projects** — Kaiming Ho. DVCon US 2010. https://dvcon-proceedings.org/wp-content/uploads/using-systemverilog-packages-in-real-verification-proj.pdf
Package organisation, namespace and "the parameter problem".
*Catalog relevance:* module/package structure guidance (analogue of SE module boundaries).

**Inheritance and polymorphism of SystemVerilog OOP for UVM verification** — Dave Rich. EDN, 21 Dec 2018. (see topic 1)

**SystemVerilog for Verification** (3rd ed.) — Chris Spear, Greg Tumbush. Springer, 2012. https://link.springer.com/book/10.1007/978-1-4614-0715-7
OOP chapters cover blueprint pattern, downcasting, virtual methods, callbacks, factory. *Catalog relevance:* textbook baseline; most engineers' only OOP training.

**The UVM Primer** — Ray Salemi. Boston Light Press, 2013. https://books.google.com/books/about/The_Uvm_Primer.html?id=h7MLngEACAAJ
Introduces OOP (classes, inheritance, polymorphism, composition) before UVM using runnable examples. *Catalog relevance:* pedagogical baseline; no patterns beyond factory/observer.

## 3. UVM coding guidelines and style guides

**Easier UVM – Coding Guidelines and Code Generation** — John Aynsley, Christoph Sühnel (Doulos). DVCon US 2014. https://dvcon-proceedings.org/wp-content/uploads/easier-uvm-coding-guidelines-and-code-generation.pdf ; guidelines PDF (version 2016-06-24): https://www.doulos.com/media/1277/easier-uvm-coding-guidelines-2016-06-24.pdf ; summary page: https://www.doulos.com/knowhow/systemverilog/uvm/easier-uvm/easier-uvm-coding-guidelines/summary-of-the-easier-uvm-coding-guidelines/
Vendor-neutral, prescriptive "one way to do it" guideline set in 18 categories (lexical, structure, transactions, sequences, phasing, objections, components, DUT connection, TLM, configuration, factory, tests, messaging, register layer, coverage) plus a Perl code generator. Representative rules: do not use field macros; avoid the `uvm_do` family; always create via factory; check `config_db::get` return values; keep sequences phase-unaware; call `super.<phase>_phase` for user base classes but not for `build_phase` of UVM bases. The 2014 paper explicitly asks the community to "converge upon some set of coding guidelines".
*Catalog relevance:* the most complete public rule set; the whitepaper should map its anti-patterns onto Easier UVM rule numbers rather than restate them.

**Easier SystemVerilog with UVM: Taming the Beast** — John Aynsley (Doulos). DVCon US 2012. https://dvcon-proceedings.org/wp-content/uploads/easier-systemverilog-with-uvm-taming-the-beast.pdf [abstract not extracted]
*Catalog relevance:* precursor argument that UVM needs a constrained subset.

**UVM Rapid Adoption: A Practical Subset of UVM** — Stuart Sutherland, Tom Fitzpatrick. DVCon US 2015. https://dvcon-proceedings.org/wp-content/uploads/uvm-rapid-adoption-a-practical-subset-of-uvm-paper.pdf ; **UVM-Light: A Subset of UVM for Rapid Adoption** — same authors, DVCon Europe 2015. https://dvcon-proceedings.org/wp-content/uploads/uvm-light-a-subset-of-uvm-for-rapid-adoption-paper.pdf
UVM has 350+ classes, 900 functions, 100 tasks; only a small portion is meant for direct use. Defines a subset for most projects.
*Catalog relevance:* evidence that API surface is itself a complexity smell; cite for "use the subset".

**UVM – Stop Hitting Your Brother: Coding Guidelines** — Rich Edelman, Chris Spear (Mentor Graphics). DVCon US 2020 (paper + presentation). https://dvcon-proceedings.org/wp-content/uploads/uvm---stop-hitting-your-brother-coding-guidelines.pdf
Style recommendations organised around clarity, simplicity, ease-of-modification, performance; framed as "tell people what to do, not what not to do". Thirteen numbered recommendations including: group values into config objects rather than individual `config_db` entries; write `do_*` methods instead of field macros; use provided set/get methods; create via factory anything you may override; give sequences user-defined virtual methods with arguments; put multiple sequences into a virtual sequence; check SystemVerilog operations (randomize return values etc.). Notes UVM "carries baggage from previous standards such as OVM, VMM, eRM, AVM".
*Catalog relevance:* most recent vendor guideline paper; it already frames guidelines as positive patterns, which the catalog should acknowledge.

**UVM Coding Guidelines: Tips & Tricks You Probably Didn't Know** — Chris Spear (Siemens). Webinar, April 2020 (Siemens news post 21 Apr 2020; 900+ attendees). https://webinars.sw.siemens.com/en-US/uvm-coding-guidelines-tips-and-tricks-you-probably-didnt-know/
Config objects vs config_db, do's and don'ts for sequence items, `uvm_do` vs atomic operations, objection alternatives, randomize checking.
*Catalog relevance:* webinar form of the 2020 paper.

**UVM Configuration DB Guidelines** — Chris Spear. Verification Horizons blog, 7 May 2020. https://blogs.sw.siemens.com/verificationhorizons/2020/05/07/uvm-configuration-db-guidelines/
Flat `config_db` with wildcard scopes causes regex matching cost; group into config objects (claims up to 10x fewer entries); wildcards at the end of scope strings.
*Catalog relevance:* the "config_db as global variable bag" smell with a performance argument.

**UVM Cookbook: UVM Guidelines** and **SystemVerilog Guidelines** — "VM Team", Siemens EDA Verification Academy; last updated March 2014 (membership required for full text). https://verificationacademy.com/cookbook/uvm-universal-verification-methodology/uvm-guidelines/ and https://verificationacademy.com/cookbook/uvm-universal-verification-methodology/systemverilog-guidelines/
Rules on classes, factory, configuration, phasing, sequences, RAL, coverage, end-of-test, macros, packages ("use import not include; one package per directory; one statement per line").
*Catalog relevance:* de facto industry baseline; largely mechanical/lexical, not pattern-level.

**Are OVM & UVM Macros Evil? A Cost-Benefit Analysis** — Adam Erickson (Mentor Graphics). DVCon US 2011; reprinted Verification Horizons vol. 7 issue 2. https://dvcon-proceedings.org/wp-content/uploads/are-ovm-uvm-macros-evil-a-cost-benefit-analysis.pdf
Benchmarks field macros (large code expansion, performance and debug cost, limited type support) and argues `uvm_do` variants (18 of them) obscure a simple 3-method API; recommends `uvm_object_utils`/`uvm_component_utils` but not field macros or `uvm_do`, and to "encapsulate repeated operations inside a custom method".
*Catalog relevance:* the canonical macro anti-pattern source; cite, do not repeat.

**lowRISC SystemVerilog Coding Style Guide for Design Verification** — lowRISC contributors (OpenTitan project). GitHub, living document. https://github.com/lowRISC/style-guides/blob/master/DVCodingStyle.md
Comportable DV style: tb/dut naming, `m_` member prefix, macro prefixing to avoid namespace pollution, explicit prohibition of `uvm_do` macros, mandatory `uvm_config_db` (not resource_db), `super.<phase>_phase` in every phase method, factory registration, config objects, bind-based SVA.
*Catalog relevance:* the only open-source, actively maintained, project-enforced DV style guide; cite for enforceability and for its macro rules. [license: not confirmed on the page fetched]

**UVMcollab – UVM Coding Guidelines / Resource Guide** — community site. https://www.uvmcollab.org/uvm/guidelines/coding-guidelines/
Aggregates Easier UVM, Verification Academy guidelines, and the two lowRISC guides. *Catalog relevance:* evidence that only four public guideline sets exist.

**Creating Useful Coding Guidelines for a Verification Environment** — Clifford E. Cummings. DVCon 2003. [listed on Sunburst/Paradigm Works index; PDF behind login, unverified]
*Catalog relevance:* earliest guideline-methodology paper by a DV author.

**UVM Message Display Commands – Capabilities, Proper Usage and Guidelines** — Cummings. SNUG Austin 2014 (best paper). [index only] ; **UVM Transactions – Definitions, Methods and Usage** — Cummings. SNUG SV 2014. [index only] ; **13 Reasons Why UVM and OVM Are Hard to Learn** — Cummings, Cliff-Note #4, 2022. [index only]
*Catalog relevance:* the 2022 note is a practitioner's list of UVM complexity causes; obtain if possible.

**Verification Intellectual Property (VIP) Recommended Practices, Version 1.0** — Accellera VIP TSC (contributors include Paradigm Works). 25 Aug 2009. https://www.accellera.org/images/downloads/standards/uvm/VIP_1.0.pdf
Defines reuse levels (interface-level, complete-testbench) and OVM/VMM interoperability practices.
*Catalog relevance:* the only standards-body "recommended practices" for VIP structure.

**Effective SystemVerilog Functional Coverage: Design and Coding Recommendations** — Jonathan Bromley, Mark Litterick, Vanessa Cooper (Verilab). SNUG UK/Austin 2016. https://www.verilab.com/post/snug-uk-2016-effective-systemverilog-functional-coverage-design-and-coding-recommendations
Coding patterns for configurable, reusable covergroups inside UVM classes using SV-2012 features.
*Catalog relevance:* coverage-class patterns; a gap area otherwise.

**Verification Prowess with the UVM Harness: Interface Techniques for Advanced Verification Strategies** — Jeff Vance, Jeff Montesano, Kevin Johnston (Verilab). SNUG Austin 2017 (best paper). https://cdn.prod.website-files.com/63f4bb21bd5303fe472ad00e/64956f2c56f9c3579f9f8451_verification_prowess_with_uvm_harness.pdf
A harness encapsulates interfaces, binds them to the DUT and publishes virtual interfaces so connections reuse from block to chip without edits.
*Catalog relevance:* the DUT-connection pattern (with Rich 2012 below).

**The Missing Link: The Testbench to DUT Connection** — David Rich (Mentor). DVCon US 2012. https://dvcon-proceedings.org/wp-content/uploads/the-missing-link-the-testbench-to-dut-connection.pdf
Compares virtual interfaces, abstract classes and bind-based connections.
*Catalog relevance:* the abstract-class (Bridge) alternative to virtual interfaces.

## 4. Horizontal and vertical reuse, layered and virtual sequences

**Slaying the UVM Reuse Dragon: Issues and Strategies for Achieving UVM Reuse** — Mike Baird (Willamette HDL), Bob Oden (Mentor). DVCon US 2016. https://dvcon-proceedings.org/wp-content/uploads/slaying-the-uvm-reuse-dragon-issues-and-strategies-for-achieving-uvm-reuse.pdf
"One of the promises of UVM is achieving such reuse. However, in reality, UVM reuse has been limited." Identifies the issues and presents a methodology for component reuse across testbenches and block-to-chip.
*Catalog relevance:* practitioner admission that reuse is not delivered by the framework alone.

**Pragmatic Verification Reuse in a Vertical World** — Mark Litterick (Verilab). DVCon US 2013. https://dvcon-proceedings.org/wp-content/uploads/pragmatic-verification-reuse-in-a-vertical-world.pdf
"Consistent efficient reuse is simply not being achieved in many companies." Gives reuse guidelines by concern (active/passive, scoreboards, checks, coverage, config, messages, end-of-test), a "problems of scale" section (environment, configuration, interface and SVA encapsulation, namespace collisions), and retrofit advice.
*Catalog relevance:* closest to an anti-pattern list for reuse (namespace collisions, non-encapsulated config); cite heavily.

**Advanced UVM Tutorial: Taking Reuse to the Next Level** — Mark Litterick, Jason Sprott, Jonathan Bromley (Verilab). DVCon Europe 2015. [archive listing only]

**Reuse Doesn't Come for Free: Learnings from a UVM Deployment** — Sumeet Gulati, Ketki Gosavi, Saumya Anvekar (NXP), Srinivasan Venkataramanan, Azhar Ahammad (CVC). DVCon Europe 2016 (presentation). https://dvcon-proceedings.org/wp-content/uploads/reuse-doesnt-come-for-free-learnings-from-a-uvm-deployment.pdf
Design partitioning at IP level, RAL predictor tweaks, factory use to ensure reusability.
*Catalog relevance:* case-study evidence of reuse cost.

**How Creativity Kills Reuse – A Modern Take on UVM/SV TB Architectures** — Andrei Vintila, Sergiu Duda (AMIQ Consulting). DVCon Europe 2022 (paper + presentation); follow-up blog and open-source ECTB library, 30 Jan 2023. https://dvcon-proceedings.org/wp-content/uploads/74423.pdf ; https://www.consulting.amiq.com/2023/01/30/amiq-ectb-externally-controlled-testbench-architecture-framework/
Argues for a fixed, type-agnostic TB architecture: the factory "is often underused, its main usage being the override function"; string-based type definitions, runtime-defined modular sequences, tests as translation layers, automated constraint/scaling. Title itself names per-engineer "creativity" as the reuse killer.
*Catalog relevance:* the strongest practitioner statement that unconstrained OOP freedom harms reuse; also an argument for a framework-level pattern (Externally Controlled Testbench).

**One Testbench to Rule Them All!** — Salman Tanvir, Markus Brosch, Amer Siddiqi (Infineon/EPOS). DVCon Europe 2021. https://dvcon-proceedings.org/wp-content/uploads/one-testbench-to-rule-them-all-paper.pdf
Base-layer testbench architecture (clocks, resets, sideband, interface UVCs) inherited by 50+ testbenches on a radar SoC; observes "custom redevelopment for every new project rather than relying on a generic reusable VIP".
*Catalog relevance:* Template Method / Layer Supertype at testbench level.

**Maximize Vertical Reuse, Building Module to System Verification Environments with UVMe** — Horace Chan, Brian Vandegriend, Deepali Joshi, Corey Goss. DVCon US 2013. https://dvcon-proceedings.org/wp-content/uploads/maximize-vertical-reuse-building-module-to-system-verification-environments-with-uvm-e-poster.pdf
Virtual sequences coordinate imported module UVCs; testflow phases in virtual-sequence base classes.

**Designing Portable UVM Test Benches for Reusable IPs** — Xiaoning Zhang. DVCon. https://dvcon-proceedings.org/wp-content/uploads/designing-portable-uvm-test-benches-for-reusable-ips.pdf [year unverified]
Distinguishes vertical (generic env for similar DUTs) and horizontal (reuse of UVC testability upward) reuse.

**Vertical Reuse of Functional Verification from Subsystem to SoC Level with Seamless SoC Emulation** — DVCon. https://dvcon-proceedings.org/wp-content/uploads/vertical-reuse-of-functional-verification-from-subsystem-to-soc-level-with-seamless-soc-emulation.pdf [authors/year unverified]
**Developing a Portable Block Testbench and Reusable SoC Verification Scenarios Using IP-XACT Based Automation** — DVCon. https://dvcon-proceedings.org/wp-content/uploads/developing-a-portable-block-testbench-and-reusable-soc-verification-scenarios-using-ip-xact-based-automation.pdf [authors/year unverified]
**A UVM Multi-Agent Verification IP Architecture to Enable Next-Gen Protocols with Enhanced Reusability, Controllability and Observability** — Prathik R, Ramesh Madatha, Girish Kumar Gupta, Tony Gladvin George (Samsung). DVCon US 2024. https://dvcon-proceedings.org/wp-content/uploads/1047.pdf
Layered-protocol VIP decomposed into synchronized agents; claims 35% VIP development reduction.
*Catalog relevance (three above):* architecture-level reuse; useful as case studies, not as pattern sources.

**Using UVM Virtual Sequencers & Virtual Sequences** — Clifford E. Cummings (Sunburst), Janick Bergeron (Synopsys). DVCon US 2016. https://dvcon-proceedings.org/wp-content/uploads/using-uvm-virtual-sequencers-virtual-sequences.pdf
When a virtual sequencer is required (only with multiple driving agents needing coordination), `m_sequencer`/`p_sequencer` semantics and macros. Follow-ups: "UVM Virtual Sequences the Easy Way" (SNUG SV 2023), "Understanding the UVM m_sequencer, p_sequencer Handles" (SNUG SV 2024), "A Unified and Simple Technique to Execute Both Sequences and Virtual Sequences" (DVCon 2025) [index only].
*Catalog relevance:* the definitive virtual-sequence guidance; the catalog should reference its decision tree.

**A Summary and Examination of UVM Virtual Sequence Techniques** — DVCon India 2025 (paper 3272). https://dvcon-proceedings.org/wp-content/uploads/1B1-DVConIndia2025_Final_Paper_3272.pdf [authors unverified]

**You Are in a Maze of Twisty Little Sequences, All Alike – or Layering Sequences for Stimulus Abstraction** — Rich Edelman, Adam Rose, Andreas Meyer, Raghu Ardeishar, Jason Polychronopoulos (Mentor). DVCon US 2010. https://dvcon-proceedings.org/wp-content/uploads/you-are-in-a-maze-of-twisty-little-sequences-all-alike-or-layering-sequences-for-stimulus-abstraction.pdf
OVM layered stimulus; introduces a layering component that avoids exotic connectivity, extended components or factory use.
*Catalog relevance:* original layering pattern.

**A Simplified Approach Using UVM Sequence Items for Layering Protocol Verification** — Christine Thomson, Haiqian Yu. DVCon US 2017. https://dvcon-proceedings.org/wp-content/uploads/a-simplified-approach-using-uvm-sequence-items-for-layering-protocol-verification.pdf
**UVM Sequence Layering for Register Sequences** — Muneeb Ulla Shariff, Sangeetha Sekar, Ravi Reddy. DVCon India 2023. https://dvcon-proceedings.org/wp-content/uploads/3B2_DVCon_India_2023_Final_Paper_285.pdf
**A UVM Test-bench Skeleton Leveraging the Event Pool and Sequence Layering** — Marcela Zachariasova, Jiri Bartak, Tomas Pehnelt, Jan Riha. DVCon Europe 2023. https://dvcon-proceedings.org/document/a-uvm-test-bench-skeleton-leveraging-the-event-pool-and-sequence-layering/ [not opened]
**Programming Model Inheritance and Sequence Reuse** — Aji Varghese (Texas Instruments). DVCon US 2016. https://dvcon-proceedings.org/wp-content/uploads/programming-model-inheritance-and-sequence-reuse.pdf
Three-layer sequence stack (register, functional, user) generated from a C spec capture, reused IP to SoC to software; claims 5x effort reduction.
*Catalog relevance (all):* layering is the one DV pattern with a mature literature; cite and move on.

**Layered Sequences** and **Virtual Sequences** — Verification Academy UVM Cookbook / Advanced UVM sessions (Tom Fitzpatrick, updated May 2021; member content). https://verificationacademy.com/cookbook/uvm-universal-verification-methodology/virtual-sequences/

**Common Challenges and Solutions to Integrating a UVM Testbench in Place of a Legacy Monolithic Testing Environment** — Frank Verhoorn (Northwest Logic), Michael Baird (Willamette HDL). DVCon US 2018. https://dvcon-proceedings.org/wp-content/uploads/common-challenges-and-solutions-to-integrating-a-uvm-testbench-presentation.pdf
*Catalog relevance:* migration/legacy case; the only "legacy testbench" paper found.

**Stacking UVCs Methodology** — Cummings et al. DVCon 2012 [index only]; **Divide and Conquer: Techniques for Creating Highly Reusable Stimulus Generation** — DVCon 2009 [index only].

## 5. Anti-patterns, pitfalls, technical debt, macro/config_db/phase misuse

Negative result first: the DVCon Proceedings Archive site search returns **nothing** for "anti-pattern", "refactoring", "technical debt", "maintainability" or "software engineering", and "pitfalls" hits only formal-coverage and PSS papers. No DV paper found uses the phrase "code smell". What exists is scattered across the guideline and reuse papers above plus the following.

**Are OVM & UVM Macros Evil?** — Erickson 2011 (topic 3). The field-macro and `uvm_do` anti-patterns, with measured cost.

**UVM – Stop Hitting Your Brother** — Edelman & Spear 2020 (topic 3). Implicit anti-pattern list: individual `config_db` values, field macros, direct property access, `new()` instead of factory create, sequences without argument APIs, multiple top-level sequences outside a virtual sequence, unchecked `randomize()`.

**Go Figure – UVM Configure: The Good, The Bad, The Debug** — Rich Edelman, Dirk Hansen (Mentor). DVCon Europe 2016. https://dvcon-proceedings.org/wp-content/uploads/go-figure-uvm-configure-the-good-the-bad-the-debug-paper.pdf
`uvm_config_db` is "a complex machine used by every SystemVerilog UVM testbench" that is hard to debug; explains UVM 1.1d vs 1.2 lookup, precedence and first/last-wins rules and proposes a simpler implementation with trace output. Search snippet (unverified in text) says most testbenches overuse it and the best way to avoid debugging it is not to use it.
**Avoiding Configuration Madness the Easy Way** — Rich Edelman. DVCon (paper 1118). https://dvcon-proceedings.org/wp-content/uploads/1118-Avoiding-Configuration-Madness-The-Easy-Way.pdf [year unverified]
Same set/get API without parameterization, precedence or lookup-algorithm changes.
**Demystifying the UVM Configuration Database** — Vanessa R. Cooper, Paul Marriott (Verilab). DVCon US 2014 (paper + poster). https://dvcon-proceedings.org/wp-content/uploads/demystifying-the-uvm-configuration-database.pdf
**Configuration in UVM: The Missing Manual** — Mark Glasser (NVIDIA). DVCon India 2014. https://dvcon-proceedings.org/wp-content/uploads/configuration-in-uvm-the-missing-manual.pdf
**The Untapped Power of UVM Resources and Why Engineers Should Use the uvm_resource_db API** — Clifford E. Cummings, Heath Chambers, Mark Glasser. DVCon US 2023. https://dvcon-proceedings.org/document/the-untapped-power-of-uvm-resources-and-why-engineers-should-use-the-uvm_resource_db-api/
*Catalog relevance (config cluster):* five papers over nine years on one API is itself evidence of an anti-pattern hotspot (global mutable state, stringly-typed lookup); the catalog should synthesize them into a single "Configuration as global variable bag" smell with the config-object pattern as the fix (Spear 2020, lowRISC, Easier UVM all agree).

**Run-Time Phasing in UVM: Ready for the Big Time or Dead in the Water?** — John Aynsley (Doulos). DVCon US 2015. https://dvcon-proceedings.org/wp-content/uploads/run-time-phasing-in-uvm-ready-for-the-big-time-or-dead-in-the-water.pdf
Phase jumping "needs to be used with great care as there are several pitfalls and no safeguards"; prefer user-defined phases over overriding pre-/post- phase methods; sequences should stay phase-unaware.
**Improving UVM Test Benches Using UVM Run-Time Phases** — Karthik Palepu, Lingkai Shi (AMD). DVCon Taiwan 2024. https://dvcon-proceedings.org/wp-content/uploads/DVCon-Taiwan-2024_1.2_AMD_Improving-UVM-test-benches-using-UVM-Run-time-phases.pdf [not opened]
**Reset Testing Made Simple with UVM Phases** — Cummings. SNUG SV 2013 [index only]. **Handling Asynchronous Reset(s) Testing by Building Reset-Awareness into UVM Testbench Components** — Wei Wei Cheong, Katherine Garden, Ana Sanz Carretero. DVCon Europe 2021 [listing only].
*Catalog relevance:* phase-jumping abuse and phase-aware sequences are documented pitfalls; cite Aynsley.

**Testing the Testbench** — Stan Sokorac (ARM). DVCon US 2016 (paper + poster). https://dvcon-proceedings.org/wp-content/uploads/testing-the-testbench.pdf
A CPU memory-subsystem testbench had 310,000 lines of code; using industry defect rates the author expects 3,000-6,000 testbench bugs, and notes that shipping untested software of this size "would be unthinkable" in the software industry but is common practice in DV. Describes a self-verifying testbench architecture.
*Catalog relevance:* the best quantitative motivation for treating DV code as software; cite in the introduction.

**Do You Verify Your Verification Components?** and **How Do You Verify Your Verification Components?** — Josh Rensch (Superion Technology), Neil Johnson (AgileSoC). DVCon US 2016. https://dvcon-proceedings.org/wp-content/uploads/do-you-verify-your-verification-components.pdf
Testing verification components against the RTL "introduces two variables"; proposes systematic unit testing with SVUnit.
**Unit Testing Your Way to a Reliable Testbench** — Neil Johnson. Verification Horizons vol. 11 no. 2, June 2015. https://verificationacademy.com/verification-horizons/june-2015-volume-11-issue-2/unit-testing-your-way-to-a-reliable-testbench/
**SVUnit** (open-source SV unit test framework, AgileSoC). Verification Academy track "An Introduction to Unit Testing with SVUnit". https://verificationacademy.com/topics/systemverilog/an-introduction-to-unit-testing-with-svunit/
*Catalog relevance:* unit testing of testbench code is the one SE practice with a dedicated DV tool and papers; it is not a pattern but belongs in the "practices" chapter.

**Refactoring Tactics for Cleaner RTL and Faster Simulation in Verilog and SystemVerilog** — Tom Anderson (AMIQ EDA). AMIQ EDA article, 2 Oct 2025. https://eda.amiq.com/articles/code-refactoring-verilog-systemverilog
Refactoring defined as behaviour-preserving restructuring; tool-supported rename, extract-to-function, macro expand/collapse, port propagation in DVT IDE; mentions migrating legacy verification code to UVM.
*Catalog relevance:* the only DV-specific refactoring text found; it is vendor marketing and not a catalog of testbench refactorings.

**Verification Gentleman: An Overview of UVM End-of-Test Mechanisms** — Tudor Timi, 25 Mar 2016. https://blog.verificationgentleman.com/2016/03/25/an-overview-of-uvm-end-of-test-mechanisms.html [not opened]
*Catalog relevance:* objection misuse is a known pitfall area.

**Tips for New UVM Users** — Verification Horizons blog, 1 Apr 2020. https://blogs.sw.siemens.com/verificationhorizons/2020/04/01/tips-for-new-uvm-users/ [not opened]

Not found despite targeted searches: any DV paper on deep-inheritance hierarchies as a smell (only Nelson 2016 and Rich 2010 mention "gratuitous"/"bloated" hierarchies in passing); any paper on over-generalization or premature abstraction in VIP beyond the AMIQ 2022 "creativity" argument; any empirical study of testbench defect classes; any DV use of SE test-smell taxonomies (e.g. TestSmellDetector) even though those exist in SE literature.

## 6. Testbench documentation practices

Negative result: no DVCon paper found on documenting verification code (site search "documentation" hits only register/HSI documentation). Practice is visible only in tools and forum threads.

**UVM 1.2 Class Reference (HTML)** — Accellera, hosted at Verification Academy. Footer: "Generated by Natural Docs, version Development Release 01-12-2008 (1.35 base)". https://verificationacademy.com/verification-methodology-reference/uvm/docs_1.2/html/index.html
*Catalog relevance:* the UVM library itself is documented with NaturalDocs comment conventions, which is the de facto SV doc standard.

**hdl_api_doc_test** — brabect1 (GitHub, Apache-2.0, undated). https://github.com/brabect1/hdl_api_doc_test
Compares Doxygen 1.8.2 (needs the DoxygenFilterSystemVerilog Perl filter that rewrites SV to C++), Natural Docs 1.52 and 2.x on SV; NaturalDocs needs no full parser and has UVM precedent; neither supports JavaDoc markup for SV.

**Documenting SystemVerilog with Sphinx** — Matthew Ballance. Bits, Bytes and Gates blog, 24 Jan 2022. https://bitsbytesgates.com/2022/01/24/documenting-systemverilog-with-sphinx.html
Pipeline: Verilator preprocess (keeps comments) -> DoxygenFilterSystemVerilog -> Doxygen XML -> Breathe -> Sphinx, so narrative docs can pull selected API docs (docs-as-code).
**sphinx-verilog-domain** — SymbiFlow/F4PGA (GitHub, Apache-2.0). https://github.com/SymbiFlow/sphinx-verilog-domain
Module/port/parameter level only; no class/UVM support.

Forum evidence (Verification Academy): "Document generator for SystemVerilog and UVM files", "UVM documentation generation using Doxygen", "Documenting OVM based verification code: Natural Docs help needed". https://verificationacademy.com/forums/uvm/uvm-documentation-generation-using-doxygen
*Catalog relevance:* documentation tooling for SV classes is fragmented (three half-solutions); a "documented interface" pattern in the catalog would need to pick NaturalDocs-style comments and say so.

**lowRISC DV style guide** (topic 3) is the only guideline found that mandates a documentation/comment convention for DV code. [specific rule text not verified]

---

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

## Already covered: what the whitepaper should cite rather than restate

- Factory as GoF Factory, analysis port as Observer, Singleton for UVM globals: Nelson 2016; Rich 2019 (EDN); Rich & Erickson (Yin and Yang); Cummings SNUG 2012.
- Full GoF-pattern demonstrations in UVM: Tomušilović & Arbel 2018 (12 patterns); Tomušilović & Minović 2017 (State/Mediator/Template Method for FSMs); Yeluri & Nair 2019.
- Interface classes, why they matter, why adoption lagged: Rich 2010; Sokorac 2016; Goyal & Refice 2024; Doulos "is-a / can-do / has" rule.
- Mixins and constraint policies: Timi 2014, 2015, 2020; Morris 2021.
- Macro cost-benefit (field macros, uvm_do): Erickson 2011; reinforced by Easier UVM, lowRISC, Edelman & Spear 2020.
- config_db problems and the config-object fix: Cooper & Marriott 2014; Glasser 2014; Edelman & Hansen 2016; Spear 2020; Cummings et al. 2023.
- Phase jumping and run-time phase pitfalls: Aynsley 2015.
- UVM subset / complexity: Sutherland & Fitzpatrick 2015 (two papers); Aynsley 2012.
- Public guideline sets (there are exactly four widely cited): Easier UVM (Doulos 2014/2016), Verification Academy UVM & SV Guidelines (2014), lowRISC DV style (living), Edelman & Spear 2020. Plus Hunter's book (2015) and Accellera VIP 1.0 (2009).
- Virtual sequences and layering: Cummings & Bergeron 2016; Edelman et al. 2010; Thomson & Yu 2017; Varghese 2016.
- Vertical/horizontal reuse problems and guidelines: Litterick 2013; Baird & Oden 2016; Gulati et al. 2016; Tanvir et al. 2021; Vintila & Duda 2022.
- DUT connection: Rich 2012; Vance/Montesano/Johnston 2017; Timi 2015 (abstract proxy).
- Testbench-as-software motivation and unit testing: Sokorac 2016; Rensch & Johnson 2016; Johnson 2015; SVUnit.
- A prior "pattern library" proposal to position against: Foster, Horn, Oden, Salla, van der Schoot 2016.
