---
id: moc-configuration-and-wiring
type: moc
domain: [configuration, wiring, bfm, probing]
tags: [moc, configuration, uvm]
---
# MOC — Configuration, Wiring & Whitebox Probing

How to eliminate `uvm_config_db` string sprawl, parameter ripple across UVM classes, and VPI/`+acc` probing overhead.

## Patterns (`patterns/catalog/cfg-*`)

- [[cfg-config-object]] — One typed configuration object per agent/env instead of scattered scalar keys
- [[cfg-typed-config]] — Self-validating, immutable-after-build configuration objects
- [[cfg-explicit-wiring]] — Explicit hierarchical handle assignment over wildcard `uvm_config_db` lookups
- [[cfg-abstract-bfm]] — Unparameterized abstract BFM/proxy boundary isolating RTL parameters and enabling dual-top emulation

## Smells & Anti-Patterns (`patterns/catalog/cfg-*`)

- [[cfg-stringly-config]] — Unvalidated string keys & wildcard globs in `uvm_config_db`
- [[cfg-service-locator]] — Hidden global `uvm_resource_db`/`config_db` lookups mid-simulation
- [[cfg-mutable-after-build]] — Using config objects as unsynchronized runtime message buses
- [[cfg-parameter-leakage]] — `#(WIDTH)` rippling up through agent, env, and test classes (destroying factory overrides)

## Production Implementations (`libraries/`)

- **Typed Validated Config & Plusargs:** [libraries/std_uvm_config](../libraries/std_uvm_config/README.md) — strict width/sign/enum/read-only validation + EOT unused-resource audit with Levenshtein typo hints (direct implementation of [[cfg-typed-config]]).
- **Zero-VPI Whitebox RTL Probing:** [libraries/std_uvm_probe](../libraries/std_uvm_probe/README.md) — `bind`-based typed signal probing without `+acc`/VPI overhead.

## Literature & Manuscript

- [[venue-verilab-dvcon]] — Verilab reuse tutorials, *Configuration Conundrum* (Policy pattern), *My Testbench Used to Break! Now it Bends*
- [[venue-siemens-verification-horizons]] — Parameterized UVM pitfalls, Dual-Top / BFM-Proxy architectures, `config_db` performance
- Generated Indexes: [By Principle](../patterns/paper/appendix-a-by-principle.md) | [By Smell](../patterns/paper/appendix-b-by-smell.md) | [By Evidence](../patterns/paper/appendix-c-by-evidence.md)

Back to [[moc-home]].
