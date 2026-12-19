---
id: src-venue-verilab-dvcon
type: source-digest
venue: [DVCon US, DVCon Europe, Verilab]
authors: [Mark Litterick, Jonathan Bromley, Jason Sprott, Marcus Harnisch, Jeff McNeal, Kevin Vasconcellos]
domain: [uvm, reuse, configuration, ral, sva, reset]
house_rule_translation: "Preserve Verilab's config encapsulation and UVC boundary patterns while implementing all SV interfaces with plain signals on @(posedge vif.clk) (no clocking blocks, no modports)."
tags: [source, verilab, dvcon, reuse, ral]
---
# Verilab — DVCon Tutorials & Advanced UVM Papers

Digest of Verilab's landmark DVCon papers and tutorials on horizontal/vertical UVM reuse, configuration encapsulation, register modeling (RAL), policy-based configuration, and SVA encapsulation.

## Key Papers & Takeaways

### 1. Horizontal & Vertical Reuse + Configuration Encapsulation
- **Tutorial:** *Advanced UVM Tutorial: Taking Reuse To The Next Level* — Jason Sprott, Mark Litterick, Jonathan Bromley (DVCon Europe)
- **Paper:** *My Testbench Used to Break! Now it Bends* (Verilab / DVCon)
- **Core Pattern:** Encapsulate all agent/environment knobs into structured configuration objects (`uvm_object`), eliminating `uvm_config_db` string-lookup sprawl and making testbench topology adapt cleanly across RTL variants and block-to-SoC reuse.
- **Connections:** [[cfg-config-object]], [[cfg-typed-config]], [[cfg-stringly-config]], [libraries/std_uvm_config](../../libraries/std_uvm_config/README.md).

### 2. Policy Pattern for Test Configuration
- **Paper:** *Configuration Conundrum: Managing Test Configuration with a Bite Sized Solution* — Jeff McNeal, Kevin Vasconcellos (DVCon US)
- **Core Pattern:** Apply the OOP **Policy pattern** to compose and override test configurations dynamically via small, self-contained policy objects instead of monolithic config subclasses or deeply nested base tests.
- **Connections:** [[fnd-constraint-policy]], [[fnd-compose-over-inherit]], [[fnd-deep-test-hierarchy]].

### 3. Advanced UVM Register Modeling (RAL)
- **Paper:** *Advanced UVM Register Modeling – There's More Than One Way to Skin A Reg* — Mark Litterick, Marcus Harnisch (DVCon)
- **Core Pattern:** Separate register access policies, explicit vs implicit prediction, volatile/alias/quirk handling, and backdoor access behind clean RAL adapters so register sequences survive VIP swaps and SoC integration.
- **Connections:** [[wrap-third-party-vip]], [[MOC-UVC-and-VIP-Integration]].

### 4. Phase-Aware & Configuration-Aware SVA Encapsulation
- **Topic:** Binding static SystemVerilog Assertions (SVA) and protocol checker modules into dynamic, phase-aware, configuration-aware UVM environments without false errors during reset or inactive modes.
- **Connections:** [[dv-patterns-checkers-sva]], [[choose-reset-strategy]], [libraries/std_credit](../../libraries/std_credit/README.md).

Back to [[MOC-Literature-Index]].
