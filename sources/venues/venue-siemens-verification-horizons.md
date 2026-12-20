---
id: src-venue-siemens-vh-dvcon
type: source-digest
venue: [DVCon US, DVCon Europe, Verification Horizons, Verification Academy]
authors: [Adam Erickson, Rich Edelman, Chris Spear, Dave Rich, Tom Fitzpatrick, Hans van der Schoot]
domain: [performance, uvm, emulation, parameterized-uvm, guidelines]
house_rule_translation: "Apply all BFM-proxy and dual-top partitioning rules using plain interface signals and explicit port lists (no clocking blocks, no modports)."
tags: [source, siemens, verification-horizons, dvcon, performance, emulation]
---
# Siemens EDA / Verification Horizons / DVCon — Performance, Guidelines & Emulation

Digest of foundational DVCon and Verification Horizons work on UVM simulation performance, anti-pattern guidelines, parameterized class pitfalls, and dual-top emulation-ready architectures.

## Key Papers & Takeaways

### 1. Macro Cost-Benefit Analysis
- **Paper:** *Are OVM & UVM Macros Evil? A Cost-Benefit Analysis* — Adam Erickson (DVCon)
- **Core Takeaway:** `` `uvm_field_* `` automation macros expand into large, opaque, slow code paths that degrade simulation speed, compile time, and debuggability. Write explicit `do_copy`, `do_compare`, `do_pack`, and `convert2string` methods in hot-path transactions and reusable libraries.
- **Connections:** [[pb-diagnose-sim-bottleneck]], [[moc-sim-performance]].

### 2. Pragmatic UVM Coding Guidelines
- **Paper:** *UVM – Stop Hitting Your Brother Coding Guidelines* — Rich Edelman & Chris Spear (DVCon)
- **Core Takeaways:**
  - Manage `uvm_objection` coarsely (test/phase level + drain/heartbeat), never per-transaction inside high-frequency loops.
  - Scope `uvm_config_db` tightly; avoid wildcard lookups during `run_phase`.
  - Favor explicit, readable SV over opaque macro magic.
- **Connections:** [[cfg-service-locator]], [[cfg-explicit-wiring]], [libraries/std_uvm](../../libraries/std_uvm/README.md).

### 3. Parameterized UVM Class Pitfalls & Abstract BFMs
- **Contributors:** Dave Rich, Jonathan Bromley, Tudor Timisescu (DVCon / Verification Academy)
- **Core Takeaway:** Parameterizing a UVM agent (`my_agent #(W)`) ripples up through env and test classes, breaks polymorphic arrays and factory overrides (`#(32)` and `#(64)` are incompatible types), triggers `uvm_config_db` type mismatches, and causes `+UVM_TESTNAME` wrapper explosion. Contain RTL width parameters inside the pin interface / concrete BFM shim behind an unparameterized abstract proxy or max-width handle + runtime config width.
- **Connections:** [[cfg-parameter-leakage]], [[cfg-abstract-bfm]].

### 4. Dual-Top & BFM-Proxy Architecture (Simulation to Emulation)
- **Papers:**
  - *Off To The Races With Your Accelerated SystemVerilog Testbench* — Hans van der Schoot, Anoop Saha, Ankit Garg, K. Suresh (DVCon 2011)
  - *UVM & Emulation: How to Get Your Ultimate Testbench Acceleration Speed-Up* — Hans van der Schoot, Ahmed Yehia (DVCon Europe 2015)
- **Core Pattern:** Partition every testbench into an **HVL Top** (untimed UVM objects/proxies) and **HDL Top** (DUT + clock/reset + synthesizable pin-level BFMs), communicating at transaction granularity via BFM-Proxy pairs (SCE-MI / DPI boundary) rather than per-cycle pin wiggling.
- **Connections:** [[cfg-abstract-bfm]], [[pb-wrap-third-party-vip]].

Back to [[moc-literature-index]].
