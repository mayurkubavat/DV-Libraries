# DV-Libraries

[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

Public Obsidian-navigable, AI-operable Design Verification knowledge base, reusable SystemVerilog/UVM library suite, evidence-backed OOP/UVM pattern catalog, and classic UVM examples & protocol testbenches (formerly `mayurkubavat/UVM-Examples`).

Consolidates industry research (DVCon, SNUG, Sunburst/Paradigm Works, Verilab, Siemens Verification Horizons, Doulos, AMIQ, Accellera), an evidence-backed pattern & anti-pattern catalog, production reusable SV-2012/UVM 2020.3.1/C11 libraries, AI-executable deployment playbooks, unit/contract verification suites, and standalone UVM tutorial examples & protocol testbenches.

---

## Architecture

```text
libraries/    -> Production reusable SV-2012/UVM/C11 packages (std_uvm_*, std_<domain>) + dv_testkit
patterns/     -> Atomic pattern & smell cards (YAML frontmatter) + before/after SV examples + BibTeX
sources/      -> Immutable literature streams, venue digests, architecture proposals
playbooks/    -> AI-executable decision trees (VIP wrapping, on-the-fly reset, perf triage, 4-tier proofs)
moc/          -> Obsidian Maps of Content (start at moc/moc-home.md)
graph.json    -> Machine-readable knowledge graph compiled by tools/build_graph_index.py
examples/     -> Classic standalone UVM feature examples (uvm_barrier, uvm_heartbeat, uvm_report_catcher)
projects/     -> Classic protocol & UVM testbench projects (AHB2, AHB-APB bridge, APB2, SHA3, SPI, reusable env)
```

---

### Reusable Verification Libraries (`libraries/`)

| Layer | Directory | Packages & Interfaces | Capabilities |
| :--- | :--- | :--- | :--- |
| **`std_uvm_*`** | `libraries/std_uvm_config/` | `std_uvm_plusarg_pkg`, `std_uvm_config_pkg` | Strict width/sign/enum/read-only validation on `+uvm_set_config_*` and `uvm_config_db`, typed plusargs, EOT unused-resource audit with Levenshtein hints. |
| **`std_uvm_*`** | `libraries/std_uvm/` | `std_uvm_pkg` | `std_uvm_test`, `std_uvm_env`, `std_uvm_virtual_sequence`, `std_uvm_heartbeat`, `std_uvm_sequence_runner`, `sim_summary.json` reporting. |
| **`std_uvm_*`** | `libraries/std_uvm_probe/` | `std_uvm_probe_pkg`, `std_uvm_probe_if` | Zero-DPI, zero-VPI (`+acc`-free) typed whitebox RTL signal probing via `bind`, time-0 wildcard discovery, event-driven waits, analysis-port streaming. |
| **`std_<domain>`** | `libraries/std_rv/` | `std_rv_pkg`, `std_rv_if` | Parameterized Ready/Valid streaming UVM agent: bubble/backpressure profiles, handshake stability/X/stall monitor, heartbeat integration. |
| **`std_<domain>`** | `libraries/std_credit/` | `std_credit_pkg`, `std_credit_if` | Single-pool & multi-VC shared credit trackers, monitor, and bindable protocol checker (overflow, underflow, starvation, EOT leaks). |
| **`std_<domain>`** | `libraries/std_arb/` | `std_arb_pkg`, `std_arb_if` | Cycle-accurate `ROUND_ROBIN`, `STRICT_PRI`, `WEIGHTED_RR` arbiter predictor & monitor (one-hot, unrequested grants, work conservation, starvation). |
| **`std_<domain>`** | `libraries/std_tag/` | `std_tag_pkg` | Zero-polling ID allocator (`std_tag_pool`) and in-flight reorder/tag tracker (`std_rob_tracker`). |
| **`std_<domain>`** | `libraries/std_fifo/` | `std_fifo_pkg`, `std_fifo_if` | Sync FIFO ref queue & monitor supporting FWFT (empty cut-through) and registered-read modes, simultaneous push/pop at full, watermarks, EOT leaks. |
| **`std_<domain>`** | `libraries/std_mem/` | `std_mem_pkg`, `std_sram_if` | Sparse 64-bit associative shadow memory (`std_mem_model`) and `1RW`/`1R1W`/`2RW` SRAM collision monitor. |
| **`std_<domain>`** | `libraries/std_cdc/` | `std_cdc_pkg`, `std_cdc_sync_if`, `std_cdc_mcp_if` | Multi-clock CDC synchronizer & Gray-code bus monitor + 4-phase/2-phase MCP crossing monitor. |
| **`std_<domain>`** | `libraries/std_ecc/` | `std_ecc_pkg`, `std_ecc_if` | Extended Hamming SECDED `(8,5)`–`(128,9)`, Rocksoft/IEEE CRC & parity engine, directed/PPM fault injector, monitor. |
| **`std_<domain>`** | `libraries/std_irq/` | `std_irq_pkg`, `std_irq_if` | Cycle-accurate interrupt predictor & monitor (`W1C`/`W1S`, raw level, MSI pulses, ISR timeouts, same-cycle `hw_set` + `sw_w1c` race checks). |
| **`std_<domain>`** | `libraries/std_perf/` | `std_perf_pkg`, `std_perf_uvm_pkg`, `std_perf_probes.sv` | Latency histograms, Little's Law occupancy/bandwidth monitors, budget checker, HTML5/SQLite regression trend dashboards. |
| **Tooling** | `libraries/dv_testkit/` | `dv_docs.py`, `dv_spec.py` | NaturalDocs & `CONTRACT` verifier, `.vec` cross-language vector runner, macOS Verilator UVM shim. |

---

### Classic UVM Examples & Protocol Testbenches (`examples/`, `projects/`)

Preserved in-place from the original `UVM-Examples` repository so existing bookmarks, references, and forks continue to work without broken paths:

- **`examples/`** — Focused UVM mechanism demonstrations:
  - [`examples/uvm_barrier/`](examples/uvm_barrier/) — Synchronizing processes across UVM components with `uvm_barrier`
  - [`examples/uvm_heartbeat/`](examples/uvm_heartbeat/) — Component liveness monitoring with `uvm_heartbeat`
  - [`examples/uvm_report_catcher/`](examples/uvm_report_catcher/) — Filtering/demoting messages by ID, message, and regex
- **`projects/`** — Complete protocol & DUT UVM testbenches:
  - [`projects/ahb2_uvm_tb/`](projects/ahb2_uvm_tb/) — AMBA AHB2 UVM testbench
  - [`projects/ahb_apb_bridge_uvm_tb/`](projects/ahb_apb_bridge_uvm_tb/) — AHB-to-APB bridge UVM testbench
  - [`projects/apb2_uvm_tb/`](projects/apb2_uvm_tb/) — AMBA APB2 requester/completer UVM testbench
  - [`projects/reusable_tb_env/`](projects/reusable_tb_env/) — Reusable UVM testbench environment template
  - [`projects/sha3_uvm_tb/`](projects/sha3_uvm_tb/) — SHA-3 UVM testbench
  - [`projects/spi_uvm_tb/`](projects/spi_uvm_tb/) — SPI master/slave UVC testbench

---

## Quick Start

### Prerequisites
- **Verilator** 5.052+ (`--timing --binary`), **Verible** (`verible-verilog-syntax`), **UVM 2020.3.1** (`UVM_HOME`), **`svlang`** linter, **Python 3.11+** (`pytest`, `pyyaml`)
- **Obsidian** (optional): open this repository root directly as a vault and start at [`moc/moc-home.md`](moc/moc-home.md).

### Run Verification Suites
```bash
make vault           # Build graph.json, verify wikilinks & house rules (no clocking/modport)
make patterns-check  # Run pytest, Verible syntax check on examples, catalog schema, BibTeX cites
make docs            # Verify UVM-style NaturalDocs & CONTRACT clauses across libraries & pattern examples
make lint            # Run svlang lint across libraries + tools/lint_repo.py across all repo languages
make test            # Compile & run all Verilator + UVM 2020.3.1 + pytest library suites
make all             # Full gate: vault + patterns-check + docs + lint + test
```

## License

Licensed under the [Apache License 2.0](LICENSE).
