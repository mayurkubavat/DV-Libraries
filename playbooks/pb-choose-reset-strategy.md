---
id: pb-choose-reset-strategy
type: playbook
domain: [uvm, reset, uvc, vip]
house_rules_compliant: true
tags: [playbook, reset, uvm, on-the-fly-reset]
---
# Playbook — Choosing an On-the-Fly Reset Strategy in UVM

Mid-simulation (on-the-fly) reset is one of the highest-friction failure modes in reusable UVCs and SoC testbenches. Use this decision tree when designing any new UVC or wrapping a 3rd-party VIP.

## Strategy Comparison

| Strategy | Portability | 3rd-Party VIP Compatibility | Recommendation |
| :--- | :--- | :--- | :--- |
| **1. Explicit `handle_reset()` + Guarded `process` Kill/Restart in `run_phase`** | High | High | **Default Recommended** for reusable UVCs & SoCs |
| **2. `uvm_event_pool` Barrier + Component FSM Drain** | High | Medium–High | Good supplement for coordinating multi-agent restart barriers |
| **3. UVM Run-Time Phase Jumping (`reset_phase` ↔ `main_phase`)** | Low | Poor (many vendor VIPs hang or corrupt objections) | **Avoid** unless every VIP in the SoC explicitly certifies phase jumping |

## Mandatory Per-Component Reset Contract

Every reset-ready UVC must specify and unit-test all five behaviors:
1. **Driver:** Detect async/sync reset via `fork ... join_any` wrapped inside a protective `fork begin ... end join` guard (so `disable fork` never kills sibling threads!). Abort in-flight pin driving cleanly, drive idle/reset levels using `<=` on `@(posedge vif.clk)`, and **always complete any active `seq_item_port.item_done()`** so the sequencer never deadlocks.
2. **Sequencer:** Call `stop_sequences()` on reset entry; reject or re-synchronize sequences waiting on reset deassertion.
3. **Monitor:** Immediately abort partial frame assembly and clear transient state; **never** emit truncated/corrupted transactions to `uvm_analysis_port`.
4. **Scoreboard & Reference Model:** Flush in-flight queues/tag pools/credit trackers via an explicit `reset()` method (verify no false EOT leak errors after mid-sim reset).
5. **Bindable SVA / Protocol Checkers:** Guard properties with `disable iff (!rst_n)` and verify clean post-reset re-arming (no spurious assertions on the first cycle out of reset).

## Related References

- [[moc-uvc-and-vip-integration]]
- [[pb-wrap-third-party-vip]]
- [[prop-std-clk-rst]]
- [[pb-uvc-4-tier-proof-checklist]]
