---
id: moc-oop-design-patterns
type: moc
domain: [oop, foundations, sv-2012, uvm]
tags: [moc, oop, patterns]
---
# MOC — OOP & Design Patterns in SystemVerilog / UVM

Maps software-engineering OOP principles and Gang-of-Four patterns into SystemVerilog 1800-2012/2023 and UVM without falling into deep inheritance traps.

## Patterns (`patterns/catalog/fnd-*`)

- [[fnd-compose-over-inherit]] — Compose orthogonal behaviors instead of stacking subclass chains
- [[fnd-constraint-policy]] — Stack and swap runtime randomization constraints via Policy objects ([[venue-sv-oop-svunit]])
- [[fnd-interface-class-role]] — Pseudo-multiple inheritance & role contracts via SV-2012 `interface class` ([[venue-sv-oop-svunit]])
- [[fnd-shallow-hierarchy]] — Cap test and component inheritance depth; use delegation and factories

## Smells & Anti-Patterns (`patterns/catalog/fnd-*`)

- [[fnd-bloated-base-class]] — God base test/agent accumulating unrelated knobs
- [[fnd-clipboard-inheritance]] — Copy-paste reuse across protocol agents or tests
- [[fnd-deep-test-hierarchy]] — Fragile multi-level test subclass chains
- [[fnd-mixin-chain]] — Parameterized mixin stacks that obscure types and break factory overrides

## Literature & Manuscript

- [[lit-se-analogues]] — Mapping SE patterns (GoF, Fowler, Martin) to DV
- [[venue-sv-oop-svunit]] — Stan Sokorac (ARM), John Dickol, Eldon Nelson on SV-2012 OOP patterns
- [[venue-sunburst-paradigm]] — Cliff Cummings on UVM Factory & overrides
- Generated Indexes: [By Principle](../patterns/paper/appendix-a-by-principle.md) | [By Smell](../patterns/paper/appendix-b-by-smell.md) | [By Evidence](../patterns/paper/appendix-c-by-evidence.md)

Back to [[moc-home]].
