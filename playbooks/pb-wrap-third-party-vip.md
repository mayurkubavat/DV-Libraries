---
id: pb-wrap-third-party-vip
type: playbook
domain: [vip, uvc, architecture, reuse]
house_rules_compliant: true
tags: [playbook, vip, adapter, wrapper, anti-corruption]
---
# Playbook — Integrating & Maintaining Third-Party VIPs

Use this playbook whenever integrating commercial or external Verification IP (Synopsys, Cadence, Avery, Siemens, or partner IP) into a project UVM environment.

## Decision Rule: Never Leak Vendor Types

Never reference vendor VIP transaction classes, enums, config objects, or callbacks directly inside project scoreboards, virtual sequences, or tests. Always interpose an **Anti-Corruption Wrapper**.

## Five-Part Integration Architecture

1. **Wrapper Component (`<proj>_<proto>_vip_wrapper extends uvm_env`):**
   - Instantiates the vendor VIP agent/env internally.
   - Accepts **only** a strongly typed project config object ([[cfg-typed-config]]) and translates it into vendor-specific config fields during `build_phase`.
   - Owns all vendor `uvm_config_db` wiring so string keys never escape to the SoC testbench ([[cfg-explicit-wiring]]).
2. **TLM Adapter / Translator:**
   - Converts vendor monitor transactions into canonical project `uvm_sequence_item`s broadcast on standard `uvm_analysis_port`s (clone before mutating).
   - Converts canonical project sequences / RAL accesses (`uvm_reg_adapter`) into vendor driver sequence items.
   - Exposes a uniform project error-injection policy interface ([[fnd-interface-class-role]]) mapped to vendor callbacks or error knobs.
3. **Clock, Reset & Power-Domain Boundary Shim:**
   - Keep pin-level harness connections using plain signals (`@(posedge vif.clk)` with `<=`; **no `clocking` blocks, no `modport`s**).
   - Gate or quiesce vendor protocol checks cleanly across UPF power-down/isolation and mid-simulation reset transitions ([[pb-choose-reset-strategy]]).
4. **Structured Message Normalization (`uvm_report_catcher` Errata Registry):**
   - Normalize noisy vendor severities into project failure signatures.
   - Any demoted vendor error for a known RTL or VIP erratum **must** carry a bug ID, owner, and expiry milestone; audit demotions in `report_phase`.
5. **VIP Upgrade Canary Suite (Mandatory Gate):**
   - Maintain a standalone <2-minute loopback smoke test per wrapped VIP exercising: (a) basic read/write/stream traffic, (b) every wrapped callback/hook, (c) error injection, (d) mid-stream reset recovery, and (e) RAL adapter read/write.
   - Run the canary suite on every vendor VIP drop *before* bumping the pinned VIP version in full-chip regressions.

## Related References

- [[moc-uvc-and-vip-integration]]
- [[lit-vip-practices]]
- [[venue-verilab-dvcon]]
- [[venue-siemens-verification-horizons]]
