# std_ecc: Extended Hamming SECDED codec, CRC/parity engine, error injector, and UVM monitor

## Map
- `sv/std_ecc_pkg.sv`: Top-level ECC and CRC verification package manifest.
- `sv/std_ecc_types.svh`: Status enum `std_ecc_status_e`, CRC selector `std_crc_kind_e`, and package `CONTRACT`.
- `sv/std_ecc_secded.svh`: Parameterized `std_ecc_secded #(DATA_W, ECC_W)` systematic Extended Hamming SECDED encoder and decoder.
- `sv/std_ecc_crc.svh`: Table-free `std_ecc_crc` calculator (`STD_CRC8_ATM`, `STD_CRC16_CCITT`, `STD_CRC32_IEEE`, `STD_CRC32C`, custom Rocksoft CRCs, and even/odd parity).
- `sv/std_ecc_injector.svh`: Deterministic single-bit, double-bit, and PPM-rate `std_ecc_injector #(DATA_W, ECC_W)` error injector with telemetry.
- `sv/std_ecc_item.svh`: Parameterized `std_ecc_item #(DATA_W, ECC_W)` sequence and analysis item (`do_copy`, `do_compare`, `convert2string`).
- `sv/std_ecc_monitor.svh`: Passive `std_ecc_monitor #(DATA_W, ECC_W)` supporting combinational (`0`) and pipelined (`>= 1`) decode latency checking.
- `sv/std_ecc_if.sv`: Pin-level `std_ecc_if #(DATA_W, ECC_W)` interface exposing raw/corrected payloads, syndrome, and CE/UE flags.
- `tests/`: Verilator + UVM 2020.3.1 suite verifying `(64,8)` RTL SECDED across all 72 single-bit flips, 200+ double-bit flips, multi-width codecs, CRC golden vectors, PPM injection, and fault catching.

## Commands
- `make docs`: Run `dv_docs.py` docstring and `CONTRACT` check.
- `make lint`: Run `uvmcheck` lint check.
- `make test`: Build and run Verilator + UVM 2020.3.1 verification suite (`UVM_HOME=$(HOME)/Tools/uvm-core/src`).

## Conventions
- SV-2012, 2-space indent, `timeunit 1ns; timeprecision 1ps;`, Accellera UVM BCL NaturalDocs docstrings.
- One class per `.svh` file matching the class name, zero `uvm_field_*` macros, and zero nested classes inside `std_ecc_if`.
- Keep `ifndef STD_ECC_IF_SV` above the interface docstring block so `dv_docs.py` attaches the docstring to `std_ecc_if`.
