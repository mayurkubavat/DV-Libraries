---
id: src-venue-sunburst-paradigm
type: source-digest
venue: [SNUG, DVCon, Sunburst Design, Paradigm Works]
authors: [Clifford E. Cummings, Janick Bergeron]
domain: [uvm, factory, sequences, scoreboards]
house_rule_translation: "Original Sunburst examples occasionally use clocking blocks or modports; translate all implementations in libraries/ and patterns/ to plain interface signals driven/sampled on @(posedge vif.clk) with <=."
tags: [source, sunburst, paradigm-works, snug, dvcon]
---
# Sunburst Design / Paradigm Works — Canonical UVM Papers

Digest of Clifford E. Cummings' foundational SNUG and DVCon papers covering UVM Factory mechanics, virtual sequence orchestration, sequencer handles, and scoreboard architectures.

## Key Papers & Takeaways

### 1. UVM Factory & Overrides
- **Paper:** *The OVM/UVM Factory & Factory Overrides – How They Work – Why They Are Important* (SNUG)
- **Core Pattern:** Always instantiate `uvm_object` and `uvm_component` derivatives via `T::type_id::create(...)` rather than `new()` so tests can apply type (`set_type_override_by_type`) or instance (`set_inst_override_by_type`) overrides without editing base agent or environment code.
- **Connections:** [[fnd-shallow-hierarchy]], [[agt-extension-point]], [[cfg-parameter-leakage]] (warning: parameterized classes break type-uniform factory overrides).

### 2. Sequences, Virtual Sequences & `m_sequencer` / `p_sequencer`
- **Papers:**
  - *UVM Virtual Sequences the Easy Way – (not the Hard Way or the other Hard Way!)* (SNUG)
  - *Understanding the UVM `m_sequencer`, `p_sequencer` Handles, and the `` `uvm_declare_p_sequencer `` Macro* (SNUG)
  - *A Unified and Simple Technique to Execute Both Sequences and Virtual Sequences* (DVCon)
  - *Using UVM Virtual Sequencers & Virtual Sequences* (with Janick Bergeron, DVCon)
- **Core Pattern:** Keep virtual sequences decoupled from rigid virtual-sequencer class hierarchies by injecting target agent sequencer handles (e.g., via environment/config wiring) rather than scattering `` `uvm_declare_p_sequencer `` coupling everywhere. Use a uniform launch pattern so block-level sequences reuse cleanly at SoC level.
- **Connections:** [[seq-virtual-coordinator]], [[seq-layered-sequencer]], [[seq-layer-reach-through]], [libraries/std_uvm](../../libraries/std_uvm/README.md).

### 3. Scoreboard Architectures
- **Paper:** *OVM/UVM Scoreboards – Fundamental Architectures* (SNUG Silicon Valley)
- **Core Pattern:** Decouple **prediction** (golden reference model) from **comparison** (in-order or out-of-order evaluator) using `uvm_tlm_analysis_fifo` wrappers and distinct analysis imp ports, keeping the reference model reusable outside UVM for standalone unit tests.
- **Connections:** [[agt-passive-monitor]], [[agt-driver-that-checks]], [[pb-uvc-4-tier-proof-checklist]].

Back to [[moc-literature-index]].
