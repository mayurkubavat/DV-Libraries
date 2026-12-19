`ifndef STD_ECC_IF_SV
`define STD_ECC_IF_SV

//------------------------------------------------------------------------------
//
// INTERFACE: std_ecc_if
//
// Parameterized synchronous ECC decoder pin interface connecting encoded input
// words (`valid`, `raw_data`, `raw_ecc`) and decoded outputs (`corr_data`,
// `syndrome`, `ce_flag`, `ue_flag`) to <std_ecc_monitor #(DATA_W, ECC_W)>.
//
// Example:
//| std_ecc_if #(.DATA_W(32'd64), .ECC_W(32'd8)) u_ecc_if (
//|   .clk   (clk),
//|   .rst_n (rst_n)
//| );
//| assign u_ecc_if.valid     = dec_valid;
//| assign u_ecc_if.raw_data  = dec_raw_data;
//| assign u_ecc_if.raw_ecc   = dec_raw_ecc;
//| assign u_ecc_if.corr_data = dec_corr_data;
//| assign u_ecc_if.syndrome  = dec_syndrome;
//| assign u_ecc_if.ce_flag   = dec_ce_flag;
//| assign u_ecc_if.ue_flag   = dec_ue_flag;
//
// CONTRACT
//   * [if.pins] Exposes `valid`, `DATA_W`-bit `raw_data` and `corr_data`,
//     `ECC_W`-bit `raw_ecc` and `syndrome`, and 1-bit `ce_flag` and `ue_flag`
//     sampled synchronously on `@(posedge clk)` with active-low reset `rst_n`.
//   * [if.latency] An input codeword sampled when `(rst_n === 1'b1) &&
//     (valid === 1'b1)` produces corresponding `corr_data`, `syndrome`,
//     `ce_flag`, and `ue_flag` `decode_latency` clock cycles later (`0` for
//     combinational decoders, `>= 1` for pipelined decoders).
//   * [if.isolation] Declares zero nested classes inside the interface so
//     multi-instance parameterization remains isolated across simulators.
//
//------------------------------------------------------------------------------
interface std_ecc_if #(
  parameter int unsigned DATA_W = 32'd64,
  parameter int unsigned ECC_W  = 32'd8
) (
  input logic clk,
  input logic rst_n
);
  timeunit 1ns;
  timeprecision 1ps;

  logic              valid;
  logic [DATA_W-1:0] raw_data;
  logic [ECC_W-1:0]  raw_ecc;
  logic [DATA_W-1:0] corr_data;
  logic [ECC_W-1:0]  syndrome;
  logic              ce_flag;
  logic              ue_flag;

endinterface : std_ecc_if

`endif // STD_ECC_IF_SV
