---
id: src-venue-sv-oop-svunit
type: source-digest
venue: [DVCon, Open Source, Verification Gentleman]
authors: [Stan Sokorac, John Dickol, Eldon Nelson, Neil Johnson, Bryan Morris, Tudor Timisescu]
domain: [oop, sv-2012, design-patterns, unit-testing, svunit]
tags: [source, dvcon, oop, interface-class, policy, svunit]
---
# SV-2012 OOP Design Patterns & SVUnit Ecosystem

Digest of key DVCon papers modernizing SystemVerilog testbenches with IEEE 1800-2012 OOP patterns and software-grade isolated unit testing.

## Key Papers & Ecosystems

### 1. SystemVerilog `interface class` & Pseudo-Multiple Inheritance
- **Paper:** *SystemVerilog Interface Classes – More Useful Than You Thought* — Stan Sokorac, ARM (DVCon)
- **Core Pattern:** Use `interface class` (pure virtual method contracts) to give transactions and components orthogonal roles (`i_resettable`, `i_serializable`, `i_load`, `i_barrier`) without violating SystemVerilog's single-inheritance restriction or bloating base classes.
- **Connections:** [[fnd-interface-class-role]], [[fnd-compose-over-inherit]], [[fnd-bloated-base-class]].

### 2. Composable Constraint Layering via Policy Classes
- **Paper:** *SystemVerilog Constraint Layering via Reusable Randomization Policy Classes* — John Dickol (DVCon)
- **Core Pattern:** Encapsulate reusable constraint sets in standalone policy objects attached to a transaction/generator at runtime so constraint layers can be added, swapped, and combined orthogonally without creating exponential subclass hierarchies.
- **Connections:** [[fnd-constraint-policy]], [[seq-stimulus-builder]], [[venue-verilab-dvcon]].

### 3. Gang-of-Four Design Patterns in SV 1800-2012
- **Paper:** *Design Patterns by Example for SystemVerilog Verification Environments Enabled by SystemVerilog 1800-2012* — Eldon Nelson (DVCon)
- **Core Pattern:** Concrete SV-2012 implementations of Factory, Strategy/Policy, Observer, Proxy, Decorator, Adapter, and Chain of Responsibility for scalable UVM libraries.
- **Connections:** [[moc-oop-design-patterns]], [[lit-se-analogues]].

### 4. SVUnit & `svlib` (Isolated TDD & CI for DV Libraries)
- **Maintainers / Contributors:** Neil Johnson, Bryan Morris (Verilab), Tudor Timisescu (*Verification Gentleman*)
- **Core Pattern:** Test individual SV modules, interfaces, reference models, constraint policies, and UVM components in complete isolation with <10-second edit-compile-run loops in CI — catching library bugs before full-chip integration. Pair with `svlib`-style utilities and negative mutation tests.
- **Connections:** [[moc-swe-and-unit-testing]], [[pb-uvc-4-tier-proof-checklist]].

Back to [[moc-literature-index]].
