---
id: moc-uvc-and-vip-integration
type: moc
domain: [uvc, vip, agents, sequences, reset]
tags: [moc, uvc, vip, agents, sequences]
---
# MOC — UVC Architecture, Sequences & Third-Party VIP Integration

End-to-end architecture for reusable Verification Components (UVCs), layered sequences, mid-simulation reset, and isolating commercial VIPs.

## Agent Patterns & Smells (`patterns/catalog/agt-*`)

- **Patterns:** [[agt-single-responsibility]], [[agt-passive-monitor]], [[agt-driver-state-machine]], [[agt-extension-point]]
- **Smells:** [[agt-driver-that-checks]], [[agt-monitor-that-drives]], [[agt-callback-sprawl]], [[agt-whole-driver-override]]

## Sequence Patterns & Smells (`patterns/catalog/seq-*`)

- **Patterns:** [[seq-layered-sequencer]], [[seq-virtual-coordinator]], [[seq-stimulus-builder]], [[seq-test-intent-oracle]]
- **Smells:** [[seq-god-sequence]], [[seq-layer-reach-through]], [[seq-object-mother]], [[seq-test-that-cannot-fail]]

## Production Domain Libraries (`libraries/`)

| Domain | Package | Key Capabilities |
| :--- | :--- | :--- |
| **UVM Base & EOT** | [std_uvm](../libraries/std_uvm/README.md) | Base test/env/vseq, `+UVM_HEARTBEAT=`, `+UVM_SEQUENCE=`, `sim_summary.json` |
| **Streaming** | [std_rv](../libraries/std_rv/README.md) | Ready/Valid UVM agent, bubble/backpressure profiles, handshake stability/X/stall monitor |
| **Flow Control** | [std_credit](../libraries/std_credit/README.md) | Single-pool & multi-VC credit trackers + bindable SVA/procedural protocol checker |
| **Arbitration** | [std_arb](../libraries/std_arb/README.md) | Cycle-accurate RR / Strict-Pri / WRR predictor & work-conservation/starvation monitor |
| **Tags & Reorder** | [std_tag](../libraries/std_tag/README.md) | Zero-polling `std_tag_pool` & `std_rob_tracker` (duplicate/phantom/timeout/EOT leak checks) |
| **FIFOs** | [std_fifo](../libraries/std_fifo/README.md) | FWFT (cut-through) & registered-read FIFO ref + simultaneous push/pop monitor |
| **Memory & SRAM** | [std_mem](../libraries/std_mem/README.md) | Sparse 64-bit shadow memory + `1RW`/`1R1W`/`2RW` SRAM collision monitor |
| **CDC / MCP** | [std_cdc](../libraries/std_cdc/README.md) | Multi-clock synchronizer, Gray-code bus & 2/4-phase MCP req/ack crossing monitors |
| **ECC / CRC** | [std_ecc](../libraries/std_ecc/README.md) | Extended Hamming SECDED, Rocksoft/IEEE CRC, directed/PPM fault injector & monitor |
| **Interrupts** | [std_irq](../libraries/std_irq/README.md) | `W1C`/`W1S`/level/MSI predictor & same-cycle `hw_set` + `sw_w1c` race monitor |

## Playbooks & Proposals

- [[pb-wrap-third-party-vip]] — Anti-Corruption Wrapper, TLM Adapter, Canary Upgrade Suite, Errata Registry
- [[pb-choose-reset-strategy]] — Portable on-the-fly reset handling for UVCs and wrapped VIPs
- [[prop-std-clk-rst]] — Clock/reset library design proposal
- Literature: [[lit-vip-practices]], [[venue-sunburst-paradigm]], [[venue-verilab-dvcon]]
- Classic Protocol Testbenches: [`projects/ahb2_uvm_tb/`](../projects/ahb2_uvm_tb/), [`projects/ahb_apb_bridge_uvm_tb/`](../projects/ahb_apb_bridge_uvm_tb/), [`projects/apb2_uvm_tb/`](../projects/apb2_uvm_tb/), [`projects/spi_uvm_tb/`](../projects/spi_uvm_tb/)

Back to [[moc-home]].
