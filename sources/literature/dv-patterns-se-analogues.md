# SE analogues for a DV pattern catalog: canon, evidence, UVM mapping, pitfalls

Compiled 2026-09-10 for the whitepaper "Software engineering principles applied to hardware Design Verification code: a pattern catalog for SystemVerilog/UVM testbenches". Method: every entry below was confirmed by a live search or fetch during compilation. The first pass used web search (publisher pages, IEEE Xplore, ACM DL, Springer, arXiv listings); after the search budget was exhausted, the remaining items were confirmed through the arXiv query API, arXiv abstract pages, the Crossref REST API, Open Library ISBN records, and direct fetches of author or publisher pages. Nothing is cited from memory alone; where a detail could not be confirmed it is marked [unverified]. Book printing dates from Open Library are given where they differ from the first-edition year. Citation counts, where given, are Crossref "is-referenced-by" counts at compile time and are indicative only.

Numbering is global across sections so the whitepaper can reuse it. Each section follows the brief: (a) canonical source, (b) empirical or survey evidence, (c) UVM mapping, (d) pitfalls and overuse critiques.

---

## 1. Design patterns (GoF, POSA) and their measured effect

### (a) Canonical sources

- [1] E. Gamma, R. Helm, R. Johnson, J. Vlissides. *Design Patterns: Elements of Reusable Object-Oriented Software*. Addison-Wesley, 1994. ISBN 978-0-201-63361-0. Source of the 23 patterns and of the two design maxims "program to an interface, not an implementation" and "favor object composition over class inheritance".
- [2] F. Buschmann, R. Meunier, H. Rohnert, P. Sommerlad, M. Stal. *Pattern-Oriented Software Architecture, Volume 1: A System of Patterns*. Wiley, 1996. ISBN 978-0-471-95869-7. Introduces the three-level split architectural pattern / design pattern / idiom (Layers, Pipes and Filters, Broker, Observer-style idioms).
- [3] J. Kerievsky. *Refactoring to Patterns*. Addison-Wesley, 2004 (Open Library records a Feb 2007 printing, 367 pp., ISBN 978-0-321-21335-8). Argues patterns should be refactored *toward* under pressure of a real smell, not designed in up front; its introduction is the usual citation for "pattern overuse" / "patternitis".

### (b) Empirical and survey evidence

- [4] C. Zhang, D. Budgen. "What Do We Know about the Effectiveness of Software Design Patterns?" *IEEE Trans. Software Engineering* 38(5):1213-1231, 2012. DOI 10.1109/TSE.2011.79. Systematic literature review; concludes the evidence base is thin, that only a few patterns (Observer, Composite, Visitor among them) have any experimental support, and that results for maintainability are mixed.
- [5] L. Prechelt, B. Unger, W. F. Tichy, P. Brössler, L. G. Votta. "A Controlled Experiment in Maintenance Comparing Design Patterns to Simpler Solutions." *IEEE Trans. Software Engineering* 27(12):1134-1144, 2001. DOI 10.1109/32.988711. Professional engineers, nine maintenance tasks; patterns usually helped or were neutral, but in some tasks the simpler solution was faster. The authors' rule: use a pattern only if the flexibility it buys is actually needed.
- [6] M. Vokáč, W. Tichy, D. I. K. Sjøberg, E. Arisholm, M. Aldrin. "A Controlled Experiment Comparing the Maintainability of Programs Designed with and without Design Patterns: A Replication in a Real Programming Environment." *Empirical Software Engineering* 9(3), 2004. DOI 10.1023/B:EMSE.0000027778.69251.1f. Replication of [5]; Observer and Decorator helped, Visitor hurt comprehension, Abstract Factory was neutral. Pattern effect is pattern-specific, not uniform.
- [7] F. Khomh, Y.-G. Guéhéneuc. "Do Design Patterns Impact Software Quality Positively?" *Proc. CSMR 2008*, pp. 274-278, IEEE. DOI 10.1109/CSMR.2008.4493325. Survey of practitioners' quality judgements; patterns were rated as *negatively* affecting several quality attributes (expandability, simplicity, understandability), contrary to folklore.
- [8] A. Ampatzoglou, S. Charalampidou, I. Stamelos. "Research state of the art on GoF design patterns: A mapping study." *Journal of Systems and Software* 86(7):1945-1964, 2013. DOI 10.1016/j.jss.2013.03.063. Maps the GoF research literature; most studies concern detection, far fewer measure quality effects.
- [9] A. Ampatzoglou et al. "The Effect of GoF Design Patterns on Stability: A Case Study." *IEEE Trans. Software Engineering* 41(8):781-802, 2015. DOI 10.1109/TSE.2015.2414917. Pattern-participating classes differ in change-proneness by pattern and by role within the pattern.
- [10] Springer chapter "Myth or Reality? Analyzing the Effect of Design Patterns on Software Maintainability" (LNCS/CCIS volume, 2012). DOI 10.1007/978-3-642-35267-6_18. Authors not confirmed during compilation [unverified authors]; found via search of the CSMR-2008 citation graph. Reports that pattern-heavy classes show lower maintainability on metric-based models.

### (c) UVM mapping

The UVM library is itself a pattern catalog in disguise: `uvm_factory` is Abstract Factory plus a registry, the analysis port/export pair is Observer, the sequencer/driver handshake is a Mediator with a Command-shaped `uvm_sequence_item`, `uvm_config_db` is a Service Locator, and the phase machinery is Template Method. The paper's contribution is therefore not "apply patterns to UVM" but "name the ones already there and give a rule for when a *further* pattern (Strategy for stimulus selection, Decorator for scoreboard filtering, Visitor for coverage walking) is warranted by a concrete change request rather than by anticipation".

### (d) Pitfalls and critiques

- [11] P. Wendorff. "Assessment of Design Patterns during Software Reengineering: Lessons Learned from a Large Commercial Project." *Proc. CSMR 2001*, pp. 77-84, IEEE Computer Society. Field report of a large commercial system where patterns were applied indiscriminately; reengineering had to *remove* patterns to recover maintainability. Canonical citation for pattern overuse.
- [5] and [6] together show the effect is task- and pattern-specific; Visitor in particular repeatedly hurts comprehension.
- [4] warns that most pattern claims rest on expert opinion, not experiment. For the DV paper this means pattern recommendations should be phrased as conditional heuristics, not as quality guarantees.

---

## 2. SOLID, dependency inversion and injection, composition over inheritance, inheritance depth

### (a) Canonical sources

- [12] R. C. Martin. "Design Principles and Design Patterns." Object Mentor white paper, 2000. Archived at web.archive.org/web/20150906155800/http://www.objectmentor.com/resources/articles/Principles_and_Patterns.pdf. First collected statement of SRP, OCP, LSP, ISP, DIP and of the "design rot" symptoms (rigidity, fragility, immobility, viscosity). The SOLID acronym is attributed to Michael Feathers, c. 2004.
- [13] R. C. Martin. *Agile Software Development: Principles, Patterns, and Practices*. Prentice Hall, 2002. ISBN 978-0-13-597444-5, 529 pp. Book-form treatment of the five principles, one chapter each. The earlier C++ Report columns "The Open-Closed Principle" (1996), "The Interface Segregation Principle" (1996) and "The Dependency Inversion Principle" (1996) are the primary sources but could not be confirmed through an indexed record during compilation [unverified as separate citations]; cite [13].
- [14] M. Fowler. "Inversion of Control Containers and the Dependency Injection pattern." martinfowler.com/articles/injection.html, January 2004. Coins "dependency injection", distinguishes constructor, setter and interface injection, and contrasts DI with Service Locator.
- [1] GoF, p. 20: "Favor object composition over class inheritance." The origin of the maxim.
- [15] B. Meyer. *Object-Oriented Software Construction*, 2nd ed. Prentice Hall, 1997 (Open Library records a 2000 printing, 1,296 pp., ISBN 978-0-13-629155-8). Source of the Open-Closed Principle in its original form (a module should be both closed for use and open for extension, achieved through inheritance).

### (b) Empirical and survey evidence

Inheritance depth (DIT) and defects:

- [16] S. R. Chidamber, C. F. Kemerer. "A Metrics Suite for Object Oriented Design." *IEEE Trans. Software Engineering* 20(6):476-493, 1994. DOI 10.1109/32.295895. Defines DIT, NOC, CBO, RFC, WMC, LCOM.
- [17] V. R. Basili, L. C. Briand, W. L. Melo. "A Validation of Object-Oriented Design Metrics as Quality Indicators." *IEEE Trans. Software Engineering* 22(10):751-761, 1996. First validation of the CK suite; DIT, RFC, CBO, NOC correlated with fault-proneness in student C++ systems.
- [18] J. Daly, A. Brooks, J. Miller, M. Roper, M. Wood. "Evaluating inheritance depth on the maintainability of object-oriented software." *Empirical Software Engineering* 1(2):109-132, 1996. DOI 10.1007/BF00368701. Controlled experiment: three levels of inheritance were maintained faster than a flat design, five levels slower. The non-monotonic result is the key finding.
- [19] L. Prechelt, B. Unger, M. Philippsen, W. Tichy. "A controlled experiment on inheritance depth as a cost factor for code maintenance." *Journal of Systems and Software* 65(2):115-126, 2003. DOI 10.1016/S0164-1212(02)00053-5. Re-examines [18]; deeper hierarchies cost more maintenance time, and the earlier "three levels help" effect was not robust.
- [20] E. Tempero, H. Y. Yang, J. Noble. "What Programmers Do with Inheritance in Java." *ECOOP 2013*, LNCS 7920, Springer. DOI 10.1007/978-3-642-39038-8_24. 93 open-source systems, >200k types: inheritance is used heavily for subtyping and reuse, far less for behaviour customisation. Useful because UVM's `extends`-everything style is exactly the pattern the study characterises.
- [21] L. Mikhajlov, E. Sekerinski. "A Study of the Fragile Base Class Problem." *ECOOP '98*, LNCS 1445, pp. 355-382, Springer, 1998. DOI 10.1007/BFb0054099. Formalises why implementation inheritance breaks subclasses when a base class changes; the theoretical backing for composition over inheritance.
- [22] A. Sabané, Y.-G. Guéhéneuc, V. Arnaoudova, G. Antoniol. "Fragile base-class problem, problem?" *Empirical Software Engineering* 21(6):2612-2657, 2016. DOI 10.1007/s10664-016-9448-2. Empirical check: the problem is real but rarer in practice than theory suggests.

Dependency injection:

- [23] H. Y. Yang, E. Tempero, H. Melton. "An Empirical Study into Use of Dependency Injection in Java." *Proc. ASWEC 2008*, IEEE. IEEE Xplore document 4483212. 34 open-source projects; DI use was uncommon and, where used, did not measurably improve coupling metrics.
- [24] R. Laigner, M. Kalinowski, L. Carvalho, D. Mendonça, A. Garcia. "Cataloging Dependency Injection Anti-Patterns in Software Systems." arXiv:2109.04256, 2021 (extends a SBES 2019 paper). Catalog of 12 DI anti-patterns; bad DI increases coupling rather than reducing it.
- [25] "Analyzing Impact of Dependency Injection on Software Maintainability." arXiv:2205.06381, 2022. Authors not captured during compilation [unverified authors]. Metric-based comparison of projects with and without DI frameworks.
- [26] R. Cabral et al. "Investigating the Impact of SOLID Design Principles on Machine Learning Code Understanding." arXiv:2402.05337, 2024. Controlled experiment with 100 practitioners; SOLID-restructured code was better understood, one of the few direct experiments on SOLID as a whole.
- [27] "Are We SOLID Yet? An Empirical Study on Prompting LLMs to Detect Design Principle Violations." arXiv:2509.03093, 2025. Shows even LLM detectors disagree on SOLID violations; SOLID adherence is hard to operationalise.

### (c) UVM mapping

Dependency inversion is what `uvm_config_db` and the factory already do for you: an agent asks for a virtual interface or a config object by name instead of constructing it, so the environment can substitute a different implementation per test. The paper's DI recommendation should be "set dependencies from the test or environment in `build_phase`, never fetch them from a global inside a driver", and the composition rule should be "extend a UVM base class to *be* a component, but compose helper objects (protocol checkers, timing models, scoreboards' comparators) rather than deepening the hierarchy past two or three levels", which is where [18] and [19] locate the cost.

### (d) Pitfalls and critiques

- Deep hierarchies cost maintenance time ([18], [19]); UVM testbenches that stack `base_test -> chip_test -> block_test -> feature_test -> variant_test` are past the depth where the studies saw gains.
- DI without discipline creates the anti-patterns in [24] (service-locator abuse, concrete-class injection, hidden dependencies through globals); in UVM the analogue is unbounded `uvm_config_db` use with wildcard paths.
- SOLID adherence is not reliably measurable ([27]); the paper should avoid claiming metric-level compliance and instead give reviewable rules.
- Open/Closed taken literally leads to speculative extension points; see section 5 on YAGNI.

---

## 3. Code smells, refactoring, and duplicated code

### (a) Canonical sources

- [28] M. Fowler (with K. Beck). *Refactoring: Improving the Design of Existing Code*, 2nd ed. Addison-Wesley, 2018. ISBN 978-0-13-475759-9. Chapter 3 "Bad Smells in Code" is the catalog: Duplicated Code, Long Function, Long Parameter List, Global Data, Mutable Data, Divergent Change, Shotgun Surgery, Feature Envy, Data Clumps, Primitive Obsession, Repeated Switches, Speculative Generality, Large Class, and others (first edition 1999).
- [29] W. J. Brown, R. C. Malveau, H. W. McCormick III, T. J. Mowbray. *AntiPatterns: Refactoring Software, Architectures, and Projects in Crisis*. Wiley, 1998. ISBN 978-0-471-19713-3. Source of The Blob (god class), Lava Flow, Spaghetti Code, Golden Hammer, Cut-and-Paste Programming; 40 antipatterns across code, architecture and management.

### (b) Empirical and survey evidence

Smells and defects/changes:

- [30] F. Khomh, M. Di Penta, Y.-G. Guéhéneuc. "An Exploratory Study of the Impact of Code Smells on Software Change-proneness." *Proc. WCRE 2009*, pp. 75-84, IEEE. 29 smells across releases of Azureus and Eclipse; smelly classes are more change-prone, and some smells matter much more than others.
- [31] F. Palomba, G. Bavota, M. Di Penta, F. Fasano, R. Oliveto, A. De Lucia. "On the diffuseness and the impact on maintainability of code smells: a large scale empirical investigation." *Empirical Software Engineering* 23(3):1188-1221, 2018. DOI 10.1007/s10664-017-9535-z (journal-first at ICSE 2018). 395 releases of 30 projects, 17,350 manually validated smell instances: smelly classes have higher change- and fault-proneness; size-related smells (Complex Class, Long Method) are the most diffuse.
- [32] D. I. K. Sjøberg, A. Yamashita, B. Anda, A. Mockus, T. Dybå. "Quantifying the Effect of Code Smells on Maintenance Effort." *IEEE Trans. Software Engineering* 39(8):1144-1156, 2013. Six developers, four functionally equivalent systems, 12 smells: smell effects on effort were small once file size was controlled; the authors recommend limiting size rather than chasing smells. The principal counter-result.
- [33] S. M. Olbrich, D. S. Cruzes, D. I. K. Sjøberg. "Are all code smells harmful? A study of God Classes and Brain Classes in the evolution of three open source systems." *Proc. ICSM 2010*, pp. 1-10, IEEE. DOI 10.1109/ICSM.2010.5609564. God and Brain classes change more and have more defects in absolute terms, but *fewer per line of code*; the harm is partly a size effect.
- [34] M. Tufano, F. Palomba, G. Bavota, R. Oliveto, M. Di Penta, A. De Lucia, D. Poshyvanyk. "When and Why Your Code Starts to Smell Bad (and Whether the Smells Go Away)." *IEEE Trans. Software Engineering* 43(11):1063-1088, 2017. DOI 10.1109/TSE.2017.2653105 (conference version ICSE 2015, pp. 403-414, DOI 10.1109/ICSE.2015.59). Most smells are introduced when the artifact is created, not by later decay; they are rarely removed by refactoring.
- [35] "Does Code Smell Frequency Have a Relationship with Fault-proneness?" arXiv:2305.05572, 2023. Authors not captured [unverified authors]. Smell density, not just presence, correlates with faults.
- [36] G. Lacerda, F. Petrillo, M. Pimenta, Y.-G. Guéhéneuc. "Code smells and refactoring: A tertiary systematic review of challenges and observations." *Journal of Systems and Software* 167, 2020. Found via search as the standard tertiary review [pages/DOI unverified]. Notes detection-tool disagreement and the weak link between smell removal and measured quality.

Duplicated code and clones:

- [37] C. K. Roy, J. R. Cordy, R. Koschke. "Comparison and evaluation of code clone detection techniques and tools: A qualitative approach." *Science of Computer Programming* 74(7):470-495, 2009. DOI 10.1016/j.scico.2009.02.007. The reference taxonomy (Type-1 to Type-4 clones) and tool survey.
- [38] E. Juergens, F. Deissenboeck, B. Hummel, S. Wagner. "Do Code Clones Matter?" *Proc. ICSE 2009*, pp. 485-495, IEEE. DOI 10.1109/ICSE.2009.5070547; also arXiv:1701.05472. Inconsistent changes to clones are frequent and a measurable share of them are faults; the strongest evidence that duplication causes defects.
- [39] C. J. Kapser, M. W. Godfrey. "'Cloning considered harmful' considered harmful: patterns of cloning in software." *Empirical Software Engineering* 13(6):645-692, 2008. DOI 10.1007/s10664-008-9076-6. Catalog of cloning patterns (forking, templating, boiler-plating, platform variation) many of which are reasonable engineering; verbatim and parameterized snippets are the harmful kinds.

### (c) UVM mapping

The DV analogues are direct. A scoreboard that also decodes packets, models timing and prints reports is a Blob; a sequence that reaches into the driver's internals is Feature Envy; a change to one transaction field that forces edits in monitor, scoreboard, coverage and three sequences is Shotgun Surgery; passing eight `bit` arguments to a task instead of a config object is Long Parameter List plus Primitive Obsession. Cloned agents per interface variant are the DV form of Type-2 clones, and [38] predicts exactly the bug class DV teams see: a fix applied to one agent copy and not the other.

### (d) Pitfalls and critiques

- Smell detectors disagree with each other and with developers ([36]); do not tie a DV coding standard to a specific detector's thresholds.
- Size explains much of the smell effect ([32], [33]); the cheap, well-supported rule is "keep components and tasks small", the expensive one is per-smell policing.
- Not all duplication is harmful ([39]); in DV, cloning an agent to fork a protocol variant can be legitimate if the copies are expected to diverge. Prefer parameterisation only when they must stay in sync.
- Smells are mostly born, not grown ([34]); review at creation time (code review, templates) beats periodic refactoring campaigns.

---

## 4. Test smells, test code quality, and xUnit fixture patterns

### (a) Canonical sources

- [40] A. van Deursen, L. Moonen, A. van den Bergh, G. Kok. "Refactoring Test Code." *Proc. 2nd Int. Conf. on Extreme Programming and Flexible Processes in Software Engineering (XP 2001)*, pp. 92-95. The original test-smell catalog: Mystery Guest, Resource Optimism, Test Run War, General Fixture, Eager Test, Lazy Test, Assertion Roulette, Indirect Testing, For Testers Only, Sensitive Equality, Test Code Duplication; plus test-specific refactorings.
- [41] G. Meszaros. *xUnit Test Patterns: Refactoring Test Code*. Addison-Wesley, 2007. ISBN 978-0-13-149505-0. 68 patterns: Four-Phase Test (setup, exercise, verify, teardown), Fresh vs Shared Fixture, Test Double taxonomy (Dummy, Stub, Spy, Mock, Fake), Test Utility Method, Parameterized Test, Conditional Test Logic as a smell, Obscure Test, Fragile Test, Erratic Test.
- [42] M. Fowler. "Mocks Aren't Stubs." martinfowler.com, revised 2 Jan 2007 (original 2004). Popularises Meszaros's double taxonomy and the classical-vs-mockist distinction.
- [43] M. Fowler. "Object Mother." martinfowler.com bliki, 24 Oct 2006. Attributes the pattern to a Thoughtworks project and to P. Schuh and S. Punke's XP Universe 2001 paper [that paper's full details unverified].
- [44] S. Freeman, N. Pryce. *Growing Object-Oriented Software, Guided by Tests*. Addison-Wesley, 2009 (Open Library records 2010, 358 pp., ISBN 978-0-321-50362-6). Book source for the Test Data Builder pattern; Pryce's 2007 blog post could not be fetched [unverified].
- [45] K. Beck. *Test-Driven Development: By Example*. Addison-Wesley, 2002 (Open Library records a Dec 2006 printing, 220 pp., ISBN 978-0-321-14653-3). Source of "Assert First", "Fixture", "Evident Data" and the red-green-refactor cycle.

### (b) Empirical and survey evidence

- [46] G. Bavota, A. Qusef, R. Oliveto, A. De Lucia, D. Binkley. "Are test smells really harmful? An empirical study." *Empirical Software Engineering* 20(4), 2015. DOI 10.1007/s10664-014-9313-0. 86% of JUnit classes had at least one smell; in a controlled experiment comprehension was about 30% better on smell-free tests.
- [47] D. Spadini, F. Palomba, A. Zaidman, M. Bruntink, A. Bacchelli. "On the Relation of Test Smells to Software Code Quality." *Proc. ICSME 2018*, pp. 12-23, IEEE. DOI 10.1109/ICSME.2018.00010. Smelly tests are more change-prone and defect-prone, and the production code they exercise is more defect-prone (Indirect Testing, Eager Test in particular).
- [48] A. Peruma, K. Almalki, C. D. Newman, M. W. Mkaouer, A. Ouni, F. Palomba. "tsDetect: an open source test smells detection tool." *Proc. ESEC/FSE 2020*, ACM. DOI 10.1145/3368089.3417921. Detector for 19 smell types, F-score about 96.5% on the benchmark; the reference tool.
- [49] A. Panichella, S. Panichella, G. Fraser, A. A. Sawant, V. J. Hellendoorn. "Test smells 20 years later: detectability, validity, and reliability." *Empirical Software Engineering* 27(7):170, 2022. DOI 10.1007/s10664-022-10207-5. Hand-annotated dataset; existing detectors have high false-positive rates and several "smells" are not judged harmful by developers. The main critique.
- [50] V. Garousi, B. Küçük. "Smells in software test code: A survey of knowledge in industry and academia." *Journal of Systems and Software* 138:52-81, 2018. DOI 10.1016/j.jss.2017.12.013. Multivocal review; 196 smell types collected from academic and grey literature.
- [51] D. Spadini, M. Aniche, M. Bruntink, A. Bacchelli. "To Mock or Not to Mock? An Empirical Study on Mocking Practices." *Proc. MSR 2017*, pp. 402-412, IEEE. DOI 10.1109/MSR.2017.61. Developers mock external and slow dependencies, rarely domain objects; mocks are kept stable over time.
- [52] E. Campos et al. "Developers perception on the severity of test smells: an empirical study." arXiv:2107.13902, 2021. Developers rate most smells low severity but acknowledge maintainability harm.
- [53] "A survey on test practitioners' awareness of test smells." arXiv:2003.05613, 2020. Practitioners introduce smells largely unaware they are catalogued.
- [54] "Refactoring Assertion Roulette and Duplicate Assert test smells: a controlled experiment." arXiv:2207.05539, 2022. Direct experiment on two of the most common smells.
- [55] D. J. Kim et al. "The secret life of test smells: an empirical study on test smell evolution and maintenance." *Empirical Software Engineering* 26, 2021. DOI 10.1007/s10664-021-09969-1. Smells persist; few are removed deliberately.
- [56] "A Large-Scale Study on the Usage of Testing Patterns that Address Maintainability Attributes." arXiv:1704.08412, 2017 (MSR 2017). Which Meszaros patterns are actually used in open source.
- [57] A. Aljohani, H. Do. "From Fine-tuning to Output: An Empirical Investigation of Test Smells in Transformer-Based Test Code Generation." *Proc. ACM SAC 2024*, pp. 1282-1291. DOI 10.1145/3605098.3636058. Generated tests inherit smells from training data.

### (c) UVM mapping

A UVM test is a Four-Phase Test written large: `build_phase`/`connect_phase` are fixture setup, `run_phase` is exercise, the scoreboard and `check_phase` are verify, `report_phase` and `final_phase` are teardown. Mystery Guest is a sequence that depends on a memory image or a `+define` the reader cannot see; Eager Test is a single `run_phase` that exercises reset, config, traffic and error injection in one go; Assertion Roulette is a scoreboard with twenty `uvm_error` calls carrying the same message; Conditional Test Logic is a checker full of `if (cfg.mode == X)` branches. The double taxonomy maps as: Dummy = an agent instantiated only so `connect_phase` does not fail, Stub = a passive responder sequence with canned replies, Spy = a monitor, Mock = a reactive slave sequence that asserts on the request it receives, Fake = a behavioural model of the DUT's neighbour.

### (d) Pitfalls and critiques

- Detector validity is the open problem ([49]); tools flag many "smells" developers do not consider harmful. The DV catalog should define smells by their *observed* consequence (long debug time, brittle regressions), not by a syntactic rule.
- Mock-heavy testbenches are brittle when the collaborator contract changes ([42] mockist critique, [51]); in DV, over-specified reactive slaves fail on benign DUT reorderings.
- Object Mother grows into a god fixture ([43], [44]); Test Data Builder (a constrained `uvm_sequence_item` with `randomize() with {}` overrides) is the DV-native replacement.

---

## 5. Reuse: product lines, framework and API design, speculative generality, YAGNI

### (a) Canonical sources

- [58] P. Clements, L. Northrop. *Software Product Lines: Practices and Patterns*. Addison-Wesley, 2001. ISBN 978-0-201-70332-0. SEI framework: core assets, variation points, the up-front investment that a product line requires before payoff.
- [59] C. W. Krueger. "Software Reuse." *ACM Computing Surveys* 24(2):131-183, 1992. DOI 10.1145/130844.130856. Survey and taxonomy; introduces "cognitive distance" between a reuse artifact and the problem, the concept behind "a reusable component you cannot understand is not reusable".
- [60] K. Cwalina, B. Abrams (3rd ed. with J. Barton). *Framework Design Guidelines: Conventions, Idioms, and Patterns for Reusable .NET Libraries*. Addison-Wesley, 2005; 2nd ed. 2008; 3rd ed. 2020, ISBN 978-0-13-589646-4. Rules for public surface area, naming, extensibility ("do not seal", "do not expose virtuals unnecessarily"), and versioning of frameworks.
- [61] J. Bloch. "How to Design a Good API and Why it Matters." *Companion to OOPSLA 2006*, pp. 506-507, ACM. DOI 10.1145/1176617.1176622. "APIs should be easy to use and hard to misuse", "when in doubt, leave it out", "public APIs are forever".
- [62] M. Fowler. "Yagni." martinfowler.com bliki, 26 May 2015. Costs of a presumptive feature: cost of build, cost of delay, cost of carry, cost of repair; explicitly says YAGNI does not forbid work that makes code easier to change.
- [28] Fowler's Speculative Generality smell: abstract classes, hooks and parameters that exist "in case" and are used once or never.

### (b) Empirical and survey evidence

- [63] W. C. Lim. "Effects of reuse on quality, productivity, and economics." *IEEE Software* 11(5):23-30, 1994. DOI 10.1109/52.311048. Two HP reuse programs: quality up, productivity up, but only after multi-year investment.
- [64] P. Mohagheghi, R. Conradi. "Quality, productivity and economic benefits of software reuse: a review of industrial studies." *Empirical Software Engineering* 12(5):471-516, 2007. DOI 10.1007/s10664-007-9040-x. 11 industrial studies; reuse lowers defect density and raises productivity, but the studies are few and mostly from large firms.
- [65] J. L. Barros-Justo, F. B. V. Benitti, S. Matalonga. "Understanding and evaluating software reuse costs and benefits from industrial cases: A systematic literature review." *Information and Software Technology*, 2024, article 107451. DOI 10.1016/j.infsof.2024.107451. Updates [64]; quantitative cost data remain scarce, and benefits are reported far more often than costs.
- [66] D. Garlan, R. Allen, J. Ockerbloom. "Architectural mismatch: why reuse is so hard." *IEEE Software* 12(6):17-26, 1995. DOI 10.1109/52.469757. Reuse fails when components make conflicting assumptions about control, data and infrastructure; the classic failed-reuse case study. Follow-up: "Architectural Mismatch: Why Reuse Is Still So Hard", *IEEE Software* 26(4):66-69, 2009, DOI 10.1109/MS.2009.86.
- [67] "Software Product Line Engineering: Adoption, Tooling and AI Era Challenges." arXiv:2605.21353, 2026. SPLE remains less adopted than other reuse techniques; SMEs practise variability management informally without the SEI framework.
- [68] "A Survey and Comparison of Industrial and Academic Research on the Evolution of Software Product Lines." arXiv:2212.05953, 2022. Maintenance and evolution cost of product lines, the part [58] under-covers.
- [69] "Variability management and software product line knowledge in software companies." *Journal of Systems and Software*, 2024 (ScienceDirect S0164121224001596). Survey: more variability needs in practice than SPLE knowledge [authors unverified].

### (c) UVM mapping

A VIP (verification IP) is a product line asset and a UVM agent's config object is its variation point; the paper can borrow [58]'s vocabulary directly. Bloch's "hard to misuse" rule becomes: an agent's public surface is its config object, its sequence library and its analysis ports, and nothing else should be reachable from a test. YAGNI is the counter-pressure: do not add a `virtual` hook, a mode enum value or a `uvm_config_db` knob until a second user exists.

### (d) Pitfalls and critiques

- The "reuse tax": generalising for a hypothetical second consumer costs now and may never pay ([62], [63], [65]); the empirical literature reports benefits far more readily than costs ([65]).
- Architectural mismatch ([66]) is the usual failure mode of reused VIP: it assumes a clock/reset scheme, a transaction model or a phase ordering the new environment does not share.
- Product lines need organisational commitment ([58], [67]); a lone team building "reusable" agents without a consumer usually produces Speculative Generality.
- The term "reuse tax" itself has no canonical academic source that could be confirmed [unverified]; use it as an informal label and cite [62] and [65] for the substance.

---

## 6. Maintainability and documentation: docs-as-code, ADRs, literate and self-documenting code, comment quality, maintainability index

### (a) Canonical sources

- [70] M. Nygard. "Documenting Architecture Decisions." Cognitect blog, 15 Nov 2011. cognitect.com/blog/2011/11/15/documenting-architecture-decisions. Origin of the ADR: Title, Status, Context, Decision, Consequences; "small, modular documents have at least a chance at being updated".
- [71] D. E. Knuth. "Literate Programming." *The Computer Journal* 27(2):97-111, 1984. DOI 10.1093/comjnl/27.2.97. Programs as literature for humans, code and explanation woven together.
- [72] S. McConnell. *Code Complete*, 2nd ed. Microsoft Press, 2004. 914 pp., ISBN 978-0-7356-1967-8. Chapter 32 "Self-Documenting Code": comments should explain *why*, not *what*; the "commenting is a design activity" argument.
- [73] R. C. Martin. *Clean Code: A Handbook of Agile Software Craftsmanship*. Prentice Hall, 2008. 431 pp., ISBN 978-0-13-235088-4. Chapter 4 "Comments": "comments are always failures" to express intent in code; the strong self-documenting position.
- [74] P. W. Oman, J. Hagemeister. "Metrics for assessing a software system's maintainability." *Proc. Conference on Software Maintenance 1992*, pp. 337-344, IEEE. Origin of the Maintainability Index (Halstead volume, cyclomatic complexity, LOC, comment ratio).

### (b) Empirical and survey evidence

- [75] E. Aghajani, C. Nagy, O. L. Vega-Márquez, M. Linares-Vásquez, L. Moreno, G. Bavota, M. Lanza. "Software Documentation Issues Unveiled." *Proc. ICSE 2019*, pp. 1199-1210, IEEE. DOI 10.1109/ICSE.2019.00122. Taxonomy of documentation problems from 878 artifacts; outdated content and missing rationale dominate.
- [76] L. Pascarella, A. Bacchelli. "Classifying Code Comments in Java Open-Source Software Systems." *Proc. MSR 2017*, pp. 227-237. DOI 10.1109/MSR.2017.63. Taxonomy of comment purposes from >2,000 manually classified comments.
- [77] D. Steidl, B. Hummel, E. Juergens. "Quality analysis of source code comments." *Proc. ICPC 2013*, pp. 83-92, IEEE. DOI 10.1109/ICPC.2013.6613836. Comment quality model (coherence with code, usefulness, consistency); many header comments are trivial restatements.
- [78] "What Do Developers Discuss about Code Comments?" arXiv:2108.07648, 2021. Stack Overflow and mailing-list mining of comment concerns.
- [79] "Comments on Comments: Where Code Review and Documentation Meet." arXiv:2204.00107, 2022. Documentation is a frequent code-review topic; reviewers ask for rationale comments.
- [80] "One Size Fits All? An Empirical Comparison of ADR Templates regarding Comprehension, Usability, and Ease of Adoption." arXiv:2604.27333, 2026. Compares ADR templates; Decision and Rationale are the core elements, other fields vary.
- [81] "Can LLMs Generate Architectural Design Decisions? An Exploratory Empirical study." arXiv:2403.01709, 2024. Notes slow ADR adoption due to capture effort.
- [82] I. Heitlager, T. Kuipers, J. Visser. "A Practical Model for Measuring Maintainability." *Proc. QUATIC 2007*, IEEE. DOI 10.1109/QUATIC.2007.7. Critiques the MI (opaque formula, averaging hides hotspots, no actionability) and proposes the SIG model of volume, duplication, unit size, unit complexity, coupling.
- [83] T. Kuipers, J. Visser. "Maintainability Index Revisited: position paper." *SQM 2007 workshop at CSMR*. Companion to [82].
- [84] A. van Deursen. "Think Twice Before Using the 'Maintainability Index'." avandeursen.com, 29 Aug 2014. Summarises the MI critique; cites D. I. K. Sjøberg, B. Anda, A. Mockus, "Questioning software maintenance metrics: a comparative case study", *Proc. ESEM 2012*, which found size underrated and composite metrics overrated.

### (c) UVM mapping

An ADR per testbench is cheap and answers the questions new DV engineers actually ask: why is this agent active on one interface and passive on another, why is the scoreboard out-of-order, why is coverage sampled in the monitor rather than the sequence. Docs-as-code fits DV naturally because the testbench, the test plan and the coverage plan already live in the same repository; the paper should recommend keeping the test plan as versioned text next to the code rather than in a separate document store. For comments, [72] and [77] justify the rule "comment the protocol assumption, not the SystemVerilog syntax".

### (d) Pitfalls and critiques

- The Maintainability Index is not a valid maintainability measure ([82], [83], [84]); do not report MI for testbenches.
- "Self-documenting code" taken to [73]'s extreme removes rationale comments, which are exactly the ones [75] and [79] show reviewers and maintainers want.
- ADRs decay if they are treated as project documents rather than repository files ([70], [81]); keep them next to the code and mark superseded ones.
- Literate programming has not been adopted at scale outside scientific computing; cite [71] as inspiration for narrative test plans, not as a recommended tool.

---

## 7. Coding standards and their empirical effect

### (a) Canonical sources

- [85] L. Hatton. "Safer language subsets: an overview and a case history, MISRA C." *Information and Software Technology* 46(7):465-472, 2004. DOI 10.1016/j.infsof.2003.09.011 [DOI unverified; ScienceDirect PII S0950584903002076 confirmed]. Argues subsets must be measurement-based; finds MISRA C 1998 rules had inconsistent defect correlation.
- [86] Google. *Google Style Guides*. google.github.io/styleguide, CC-BY 3.0. Guides for C++, Java, Python, Go, Shell, JavaScript, TypeScript and eleven other languages; the model for a house standard that is enforced by tooling.
- [87] C. Sadowski, E. Aftandilian, A. Eagle, L. Miller-Cushon, C. Jaspan. "Lessons from Building Static Analysis Tools at Google." *Communications of the ACM* 61(4):58-66, 2018. DOI 10.1145/3188720. FindBugs failed at Google for false positives and workflow friction; Tricorder succeeded by surfacing only high-value results at code-review time and by letting users "click not useful".

### (b) Empirical and survey evidence

- [88] C. Boogerd, L. Moonen. "Assessing the Value of Coding Standards: An Empirical Study." *Proc. ICSM 2008*, IEEE. Industrial MISRA C 2004 case: only a minority of rules correlated with faults, and fixing violations of the others could introduce faults; compliance for its own sake can be net negative.
- [89] B. Johnson, Y. Song, E. Murphy-Hill, R. Bowdidge. "Why don't software developers use static analysis tools to find bugs?" *Proc. ICSE 2013*, pp. 672-681, IEEE. DOI 10.1109/ICSE.2013.6606613. Interviews: false positives, poor result presentation and workflow integration are the barriers.
- [90] M. Beller, R. Bholanath, S. McIntosh, A. Zaidman. "Analyzing the State of Static Analysis: A Large-Scale Evaluation in Open Source Software." *Proc. SANER 2016*, pp. 470-481, IEEE. DOI 10.1109/SANER.2016.105. Tools are widely configured but rarely customised beyond defaults; maintainability rules are frequently disabled.
- [91] K. F. Tómasdóttir, M. Aniche, A. van Deursen. "Why and How JavaScript Developers Use Linters." *Proc. ASE 2017*, IEEE/ACM. 15 interviews: consistency, error prevention and saving review discussion time are the motives; developers adopt presets rather than curating rules.
- [92] R. P. L. Buse, W. Weimer. "Learning a Metric for Code Readability." *IEEE Trans. Software Engineering* 36(4):546-558, 2010. DOI 10.1109/TSE.2009.70. Human-judged readability correlates with defect reports and change frequency; identifier count, line length and nesting are the main negatives.
- [93] D. Binkley, M. Davis, D. Lawrie, C. Morrell. "To camelCase or under_score." *Proc. ICPC 2009*, pp. 158-167, IEEE. DOI 10.1109/ICPC.2009.5090039. Eye-tracking and timing experiment; style conventions have small but measurable comprehension effects, and training dominates.
- [94] "Impacts of coding practices on readability." *Proc. ICPC 2018*, ACM. DOI 10.1145/3196321.3196342 [authors unverified]. Survey and experiment on which practices developers believe and are shown to affect readability.

### (c) UVM mapping

DV already has lint (Verilator, commercial linters, `uvm_*` naming conventions); the SE lesson is which rules earn their keep. [88] and [87] together say: enforce a small set of rules with a demonstrated defect link (unconnected ports, blocking assignments in clocked always blocks, missing `super.build_phase`, `$display` instead of `uvm_info`) at review time, and treat purely stylistic rules as auto-formatted, never as review comments.

### (d) Pitfalls and critiques

- Rule volume does not predict fault reduction ([85], [88]); many MISRA-style rules had no measurable effect and some were counter-productive.
- False positives kill adoption ([87], [89]); a DV lint that fires on every `uvm_config_db` wildcard will be ignored.
- Style-guide conformance is a weak proxy for quality ([92], [93]); readability is real but driven by size and nesting more than by naming convention.

---

## 8. Architecture: layers, hexagonal, clean architecture, DDD, separation of concerns

### (a) Canonical sources

- [95] E. W. Dijkstra. "On the role of scientific thought." EWD447, 30 Aug 1974; reprinted in *Selected Writings on Computing: A Personal Perspective*, Springer, 1982. cs.utexas.edu/~EWD/transcriptions/EWD04xx/EWD447.html. Origin of "separation of concerns": "even if not perfectly possible, [it] is yet the only available technique for effective ordering of one's thoughts".
- [96] D. L. Parnas. "On the Criteria To Be Used in Decomposing Systems into Modules." *Communications of the ACM* 15(12):1053-1058, 1972. DOI 10.1145/361598.361623. Origin of information hiding: modularise around design decisions likely to change, not around steps of processing.
- [2] POSA Vol. 1 (1996): the Layers pattern with its explicit liabilities (cascades of changes, lower efficiency, difficulty of establishing the right granularity).
- [97] A. Cockburn. "Hexagonal Architecture." HaT Technical Report 2005.02, 4 Sep 2005; alistair.cockburn.us/hexagonal-architecture. Ports and Adapters: the application core is driven equally by users, programs, tests and batch scripts, and is testable in isolation from devices and databases.
- [98] R. C. Martin. *Clean Architecture: A Craftsman's Guide to Software Structure and Design*. Prentice Hall, 2017. 432 pp., ISBN 978-0-13-449416-6. The Dependency Rule: source-code dependencies point inward toward policy; frameworks and I/O are details.
- [99] E. Evans. *Domain-Driven Design: Tackling Complexity in the Heart of Software*. Addison-Wesley, 20 Aug 2003. 560 pp., ISBN 978-0-321-12521-7. Ubiquitous language, bounded contexts, entities/value objects/aggregates/repositories.

### (b) Empirical and survey evidence

- [100] O. Özkan, Ö. Babur, M. van den Brand. "Domain-Driven Design in Software Development: A Systematic Literature Review on Implementation, Challenges, and Effectiveness." arXiv:2310.01905, 2023. 36 studies; DDD is reported to help with microservice decomposition and communication, but evidence of effectiveness is mostly case-study level and the learning curve and "over-modelling" are the recurring challenges.
- [101] M. Waseem, P. Liang, M. Shahin, A. Di Salle, G. Márquez. "Design, Monitoring, and Testing of Microservices Systems: The Practitioners' Perspective." arXiv:2108.03384, 2021. DDD and business capability are the dominant decomposition strategies in practice.
- [102] D. Taibi, V. Lenarduzzi. "On the Definition of Microservice Bad Smells." *IEEE Software* 35(3):56-62, 2018. DOI 10.1109/MS.2018.2141031. Architecture-level anti-pattern catalog derived from practitioner interviews; the modern counterpart of [29].
- [103] T. Slater. "Quantitative Analysis of Technical Debt and Pattern Violation in Large Language Model Architectures." arXiv:2512.04273, 2025. Measures how often generated microservices violate hexagonal-architecture constraints; relevant to section 10 as well.
- [104] "Reusability in MLOps: Leveraging Ports and Adapters to Build a Microservices Architecture for the Maritime Domain." arXiv:2512.08657, 2025. Experience report applying Ports and Adapters; one of very few empirical reports on hexagonal architecture.

### (c) UVM mapping

A UVM environment is already hexagonal: sequences and the scoreboard are the core, the driver and monitor are adapters, the virtual interface is the port, and the same core is driven by directed tests, constrained-random tests or a replay of recorded traffic. The paper can present the driver/monitor/interface split as the DV instance of Ports and Adapters and the transaction-level `uvm_sequence_item` as the DDD ubiquitous-language object shared between DV, architects and firmware. Clean Architecture's Dependency Rule becomes "sequences must not import the interface or the DUT hierarchy; only the driver and monitor may".

### (d) Pitfalls and critiques

- [105] B. Foote, J. Yoder. "Big Ball of Mud." *PLoP '97*; published as Chapter 29 of *Pattern Languages of Program Design 4*, Addison-Wesley, 2000. laputan.org/mud. The most common architecture is the unstructured one, and it persists because it is cheap; layered rewrites that ignore this fail. The canonical anti-architecture paper.
- [106] F. P. Brooks Jr. "No Silver Bullet: Essence and Accidents of Software Engineering." *IEEE Computer* 20(4):10-19, 1987. DOI 10.1109/MC.1987.1663532. Architectural techniques attack accidental complexity only; the essential part remains.
- [107] B. Moseley, P. Marks. "Out of the Tar Pit." Self-published, 6 Feb 2006 (widely circulated; no indexed venue). Disagrees with Brooks that most remaining complexity is essential; identifies state, control flow and code volume as the main *accidental* sources, which is an argument against architectures that add layers and indirection.
- [2] POSA's own liability list for Layers and [100]'s "over-modelling" finding are the direct over-engineering critiques; the empirical literature on hexagonal and clean architecture is thin ([103], [104]), so the paper should present them as organising metaphors rather than validated methods.

---

## 9. Design by Contract and property-based testing (the SE analogues of assertions and constrained-random stimulus)

### (a) Canonical sources

- [108] B. Meyer. "Applying 'Design by Contract'." *IEEE Computer* 25(10):40-51, 1992. DOI 10.1109/2.161279. Preconditions, postconditions, class invariants; contracts as executable specification and as the basis for blame assignment between client and supplier.
- [15] Meyer, *Object-Oriented Software Construction*, 2nd ed., chapter 11, the book-length treatment.
- [109] K. Claessen, J. Hughes. "QuickCheck: A Lightweight Tool for Random Testing of Haskell Programs." *Proc. ICFP 2000*, pp. 268-279, ACM. DOI 10.1145/351240.351266. Properties as universally quantified predicates, random generators with size control, and shrinking of counterexamples.

### (b) Empirical and survey evidence

- [110] H.-C. Estler, C. A. Furia, M. Nordio, M. Piccioni, B. Meyer. "Contracts in Practice." *Proc. FM 2014*, LNCS 8442, pp. 230-246, Springer; arXiv:1211.4775. 21 projects, 260 MLOC, 7,700 revisions in Eiffel, C# and Java: over 33% of program elements carry contracts in most projects, preconditions dominate, and contracts are more stable across revisions than the implementations they guard.
- [111] J. Hughes. "Experiences with QuickCheck: Testing the Hard Stuff and Staying Sane." In *A List of Successes That Can Change the World*, LNCS 9600, pp. 169-186, Springer, 2016. DOI 10.1007/978-3-319-30936-1_9. Industrial lessons from Ericsson, Volvo and others: model the specification, generate against the model, shrink aggressively; bugs found were in the spec as often as in the code.
- [112] J. Hughes, B. C. Pierce, T. Arts, U. Norell. "Mysteries of DropBox: Property-Based Testing of a Distributed Synchronization Service." *Proc. ICST 2016*, pp. 135-145, IEEE. DOI 10.1109/ICST.2016.37. PBT against a black-box service found real inconsistencies.
- [113] H. Goldstein, J. W. Cutler, D. Dickstein, B. C. Pierce, A. Head. "Property-Based Testing in Practice." *Proc. ICSE 2024*, pp. 1-13, ACM. DOI 10.1145/3597503.3639581. Interview study at Jane Street: PBT is valued for finding deep bugs and for documenting invariants, but writing generators and good properties is the adoption cost.
- [114] A. Keles, J. Shi, N. Kamath, T. N. Liu, C. Mert, H. Goldstein, B. C. Pierce, L. Lampropoulos. "Etna: An evaluation platform for property-based testing." arXiv:2603.27002, 2026. Benchmarks generator strategies across five languages; generator quality dominates bug-finding rate.
- [115] R. Tjoa, P. Garg, H. Goldstein, T. Millstein, B. Pierce, G. Van den Broeck. "Tuning Random Generators: Property-Based Testing as Probabilistic Programming." arXiv:2508.14394, 2025. Automatic tuning of generator distributions to hit rare cases, the SE version of coverage-driven constraint tuning.

### (c) UVM mapping

DbC maps almost one-to-one: an SVA `assert property` on an interface is a precondition (on the DUT's inputs) or a postcondition (on its outputs), an invariant is a `always` property over internal state, and blame assignment is the difference between "the stimulus violated the protocol" (precondition failure, fix the sequence) and "the DUT violated it" (postcondition failure, file a bug). Constrained-random stimulus *is* property-based testing: `constraint` blocks are generators, the scoreboard's compare is the property, and functional coverage is the SE community's still-missing generator-quality metric that [114] and [115] are only now building. Shrinking has no UVM equivalent; the paper can flag that gap.

### (d) Pitfalls and critiques

- Contracts mostly express simple facts ([110]: preconditions dominate and are typically null/range checks); deep invariants are rare because they are hard to write, which is also DV's experience with end-to-end assertions.
- PBT's cost is in generators and properties, not in the tool ([113]); the DV parallel is that constraint writing and scoreboard modelling dominate testbench effort.
- Random generation without distribution control misses corner cases ([114], [115]), which is the argument for coverage-driven constraint refinement rather than "more seeds".
- Property failures with no shrinking produce long counterexamples ([109]); DV's equivalent is a 10-million-cycle failing seed, and the paper should recommend test-length constraints and checkpointing.

---

## 10. Newer topics

### 10(a) Quality of AI/LLM-generated code (2021-2026)

#### (a) Canonical / earliest sources

- [116] H. Pearce, B. Ahmad, B. Tan, B. Dolan-Gavitt, R. Karri. "Asleep at the Keyboard? Assessing the Security of GitHub Copilot's Code Contributions." *Proc. IEEE Symposium on Security and Privacy 2022*; arXiv:2108.09293. 89 scenarios, 1,689 programs, about 40% vulnerable. The first large quality study of Copilot output.
- [117] M. L. Siddiq, S. H. Majumder, M. R. Mim, S. Jajodia, J. C. S. Santos. "An Empirical Study of Code Smells in Transformer-based Code Generation Techniques." *Proc. SCAM 2022*, pp. 71-82, IEEE. DOI 10.1109/SCAM55253.2022.00014. Code smells and security smells in both training data and generated output.

#### (b) Empirical evidence

- [118] Y. Liu, T. Le-Cong, R. Widyasari, C. Tantithamthavorn, L. Li, X.-B. D. Le, D. Lo. "Refining ChatGPT-Generated Code: Characterizing and Mitigating Code Quality Issues." arXiv:2307.12596, 2023 (later ACM TOSEM). 4,066 generated programs; 1,930 had maintainability issues; static-analysis feedback let the model self-repair over 20% of them.
- [119] GitClear. "Coding on Copilot: 2023 Data Suggests Downward Pressure on Code Quality." Industry report, Jan 2024. 153 million changed lines 2020-2023; code churn (reverted or rewritten within two weeks) projected to double versus 2021, and copy/pasted code rising relative to moved (refactored) code. Grey literature; cite as an industry signal, not as peer-reviewed evidence.
- [120] M. Borg, D. Hewett, N. Hagatulah, D. Couderc, E. Söderberg, L. Graham, P. Kini, D. Farley. "Echoes of AI: Investigating the Downstream Effects of AI Assistants on Software Maintainability." arXiv:2507.00788, 2025 (registered report arXiv:2408.10758, 2024). Controlled study of evolving AI-co-developed code; no consistent maintainability degradation found. The main null result.
- [121] D. Ghosh Paul, H. Zhu, I. Bayley. "Investigating The Smells of LLM Generated Code." arXiv:2510.03029, 2025. Four models; on average 63% more smells than professional baselines.
- [122] A. Velasco, D. Rodriguez-Cardenas, D. Khati, D. N. Palacio, L. R. Alif, D. Poshyvanyk. "A Causal Perspective on Measuring, Explaining and Mitigating Smells in LLM-Generated Code." arXiv:2511.15817, 2025. Prompt design and model architecture causally affect smell propensity.
- [123] A. Santa Molison, M. Moraes, G. Melo, F. Santos, W. K. G. Assunção. "Is LLM-Generated Code More Maintainable & Reliable than Human-Written Code?" arXiv:2508.00700, 2025. Fewer bugs overall but structural issues on harder problems.
- [124] A. Sabra, O. Schmitt, J. Tyler. "Assessing the Quality and Security of AI-Generated Code: A Quantitative Analysis." arXiv:2508.14727, 2025. Functional pass rate does not correlate with quality-metric results.
- [125] Y. Ji, J. Wang, Y. Zhou, F. Chen, H. Yang. "An Exploratory Study on LLM-Generated Code and Comments in Code Repositories." arXiv:2607.01867, 2026. Substantial intra-repository clones in LLM-generated code, which links this topic back to section 3.
- [126] Ottenhof, Penner, Hindle, Lutellier. "How do Agents Refactor: An Empirical Study." arXiv:2601.20160, 2026. Agent refactorings are dominated by annotation and cosmetic changes; one agent significantly increased refactoring smells.
- [127] Y. Mundhra, M. Valk, M. Izadi. "Evaluating Large Language Models for Functional and Maintainable Code in Industrial Settings: A Case Study at ASML." arXiv:2509.12395, 2025. Industrial (semiconductor-equipment) setting; prompting style affected build-integration success.
- [128] "On the Diffusion of Test Smells in LLM-Generated Unit Tests." *ACM Trans. Software Engineering and Methodology*, 2026. DOI 10.1145/3838597 [authors unverified]. Generated tests carry the classic test smells of section 4.
- [129] "Assessing automatically-generated tests code quality: beyond traditional test smells." *Empirical Software Engineering*, 2025. DOI 10.1007/s10664-025-10718-x [authors unverified].
- [57] Aljohani and Do (SAC 2024) on test smells in transformer-generated tests.
- [103] Slater (arXiv:2512.04273) on architectural violations in generated code.
- [130] Fang et al. "From Conversation to Contribution: Characterizing Coding Agent in Open-Source Software." arXiv:2607.05677, 2026. No broad deterioration in quality signals from agent PRs, yet maintainers perceive the code as harder to maintain.

#### (c) UVM mapping

LLM-generated UVM code will show the same profile the SE studies report: functionally plausible, smell-dense, clone-heavy ([121], [125]), with security-style errors replaced by protocol-assumption errors. The catalog's smell definitions therefore double as a review checklist for generated testbench code, and the paper can argue that a pattern catalog is *more* valuable, not less, once generation is cheap, because review becomes the bottleneck.

#### (d) Pitfalls and critiques

- The evidence is split: smell-count studies show degradation ([121], [122]), evolution studies show none ([120], [130]); the paper should not overclaim in either direction.
- Most studies measure snippets or competition problems ([123]), not multi-file testbenches; generalisation to UVM is an assumption.
- Industry reports such as [119] have no peer review and undisclosed sampling.

### 10(b) Minimalism and first-principles design

#### (a) Canonical sources

- [131] J. Ousterhout. *A Philosophy of Software Design*, 2nd ed. Yaknyam Press, 26 Jul 2021. 196 pp., ISBN 978-1-7321022-1-7 (1st ed. 2018). Complexity as the enemy; deep modules (small interface, large functionality) versus shallow ones; "classitis"; information hiding as the goal of modularity; comments as design; strategic versus tactical programming.
- [96] Parnas 1972: the origin of information hiding that [131] builds on.
- [106] Brooks 1987 and [107] Moseley and Marks 2006: the essential/accidental complexity framing.
- [62] Fowler's YAGNI and [28]'s Speculative Generality smell: the minimalism side of the same argument.

#### (b) Empirical evidence

Direct empirical tests of Ousterhout's claims could not be found during compilation [no confirmed study]. Indirect support: size dominates maintenance effort in [32] and [84]; shallow, many-class designs match the god-class and feature-envy findings in [33]; the DI anti-pattern catalog [24] documents over-abstraction costs.

#### (c) UVM mapping

Ousterhout's "deep module" is the right target for an agent: a small config object and sequence API on the outside, all protocol knowledge inside. "Classitis" is the UVM habit of one class per trivial variant (a dozen `*_seq` classes differing by one constraint). The paper's first-principles chapter can use [131] to justify a rule of thumb: a new class must hide a decision that would otherwise leak; otherwise it is a constraint, a parameter or a config field.

#### (d) Pitfalls

- [131] is an opinion book by a single author with no controlled evidence; present it as a design philosophy consistent with [96] and [32], not as a validated method.
- Minimalism conflicts with the reuse and product-line advice of section 5; the paper needs an explicit tie-breaker (a second concrete consumer justifies generality, nothing else does).

---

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
