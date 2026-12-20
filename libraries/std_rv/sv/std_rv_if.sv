`ifndef STD_RV_IF_SV
`define STD_RV_IF_SV

//------------------------------------------------------------------------------
//
// INTERFACE: std_rv_if
//
// Parameterized SV-2012 synchronous ready/valid handshake interface carrying
// active-high `valid`, active-high `ready`, and typed payload `data` (`T`)
// synchronized to `clk` with active-low reset `rst_n`.
//
// Example:
//| std_rv_if #(rv_pkt_t) u_src_if (
//|   .clk   (clk),
//|   .rst_n (rst_n)
//| );
//
// CONTRACT
//   * [rv.if_pins] Exposes `valid`, `ready`, and parameterized `T data` timed
//     to rising `clk` edges under active-low `rst_n`, with zero nested classes
//     or non-blocking event triggers inside the interface scope.
//   * [rv.if_handshake] A beat transfers on `@(posedge clk)` if and only if
//     `rst_n === 1'b1`, `valid === 1'b1`, and `ready === 1'b1`.
//
//------------------------------------------------------------------------------
interface std_rv_if #(
  type T = logic [31:0]
) (
  input logic clk,
  input logic rst_n
);
  timeunit 1ns;
  timeprecision 1ps;

  logic valid;
  logic ready;
  T     data;

endinterface : std_rv_if

`endif // STD_RV_IF_SV
