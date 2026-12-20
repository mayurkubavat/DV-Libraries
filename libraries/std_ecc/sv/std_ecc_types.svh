//------------------------------------------------------------------------------
//
// FILE: std_ecc_types.svh
//
// SECDED decode status enumerations, standard CRC polynomial selectors, and
// normative CONTRACT specification for <std_ecc_pkg>.
//
// CONTRACT
//   * [ecc.status] <std_ecc_status_e> classifies decoded codewords into
//     `STD_ECC_NONE` (clean codeword), `STD_ECC_CE` (single-bit correctable
//     error in data, Hamming checkbit, or overall parity bit), and `STD_ECC_UE`
//     (double-bit or detected uncorrectable multi-bit error).
//   * [ecc.secded] <std_ecc_secded #(DATA_W, ECC_W)> implements systematic
//     Extended Hamming SECDED for any `(DATA_W, ECC_W)` satisfying
//     `(1 << (ECC_W - 1)) >= (DATA_W + ECC_W)`, placing Hamming parity bits at
//     1-based positions `1 << p`, data bits in ascending non-power-of-two
//     positions, and overall even parity across data and Hamming bits in
//     `ecc[ECC_W-1]`.
//   * [ecc.crc] <std_ecc_crc> computes `STD_CRC8_ATM`, `STD_CRC16_CCITT`,
//     `STD_CRC32_IEEE`, `STD_CRC32C`, arbitrary 1..32-bit parameterized CRCs,
//     and even/odd parity bits.
//   * [ecc.inj] <std_ecc_injector #(DATA_W, ECC_W)> injects deterministic
//     single-bit, double-bit, and seeded parts-per-million (`ce_rate_ppm`,
//     `ue_rate_ppm`) bit flips while tracking `ce_injected` and `ue_injected`.
//   * [ecc.item] <std_ecc_item #(DATA_W, ECC_W)> carries `raw_data`, `raw_ecc`,
//     `corr_data`, `syndrome`, `status`, and `cycle` without `uvm_field_*`
//     macros.
//   * [ecc.mon] <std_ecc_monitor #(DATA_W, ECC_W)> checks `STD_ECC_CTRL_X`,
//     `STD_ECC_FLAG_MISMATCH`, optional `STD_ECC_SYNDROME_MISMATCH`, and
//     `STD_ECC_CORR_MISMATCH` across combinational or pipelined decoders,
//     broadcasts <std_ecc_item #(DATA_W, ECC_W)> on `ap`, and logs a clean/CE/UE
//     summary in `report_phase` under `STD_ECC`.
//
//------------------------------------------------------------------------------

`ifndef STD_ECC_TYPES_SVH
`define STD_ECC_TYPES_SVH

typedef int unsigned std_ecc_u32_t;

// Enum: std_ecc_status_e
//
// Extended Hamming SECDED decode outcome classification.
//
//   STD_ECC_NONE - Zero detected bit errors (`syndrome == '0`).
//   STD_ECC_CE   - Single-bit correctable error in data or ECC checkbits.
//   STD_ECC_UE   - Double-bit or detected uncorrectable multi-bit error.
typedef enum logic [1:0] {
  STD_ECC_NONE = 2'd0,
  STD_ECC_CE   = 2'd1,
  STD_ECC_UE   = 2'd2
} std_ecc_status_e;

// Enum: std_crc_kind_e
//
// Canonical CRC polynomial profile selector for <std_ecc_crc::calc_crc>.
//
//   STD_CRC8_ATM    - CRC-8/ITU-ATM (`poly=8'h07`, `init=8'h00`, `"123456789" -> 8'hF4`).
//   STD_CRC16_CCITT - CRC-16/CCITT-FALSE (`poly=16'h1021`, `init=16'hFFFF`, `"123456789" -> 16'h29B1`).
//   STD_CRC32_IEEE  - CRC-32/ISO-HDLC (`poly=32'h04C1_1DB7`, reflected, `"123456789" -> 32'hCBF4_3926`).
//   STD_CRC32C      - CRC-32C/Castagnoli (`poly=32'h1EDC_6F41`, reflected, `"123456789" -> 32'hE306_9283`).
typedef enum logic [1:0] {
  STD_CRC8_ATM    = 2'd0,
  STD_CRC16_CCITT = 2'd1,
  STD_CRC32_IEEE  = 2'd2,
  STD_CRC32C      = 2'd3
} std_crc_kind_e;

`endif // STD_ECC_TYPES_SVH
