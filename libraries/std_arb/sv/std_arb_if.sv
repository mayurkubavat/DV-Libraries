`ifndef STD_ARB_IF_SV
`define STD_ARB_IF_SV

//------------------------------------------------------------------------------
//
// INTERFACE: std_arb_if
//
// Parameterized synchronous arbiter pin interface connecting `N` requester
// lines (`req`), `N` grant lines (`gnt`), and downstream acceptance (`ready`)
// to <std_arb_monitor #(N)>.
//
// Example:
//| std_arb_if #(.N(32'd4)) u_arb_if (
//|   .clk   (clk),
//|   .rst_n (rst_n)
//| );
//| assign u_arb_if.req   = arb_req;
//| assign u_arb_if.gnt   = arb_gnt;
//| assign u_arb_if.ready = arb_ready;
//
// CONTRACT
//   * [if.pins] Exposes `N`-bit `req`, `N`-bit `gnt`, and 1-bit `ready` sampled
//     synchronously on `@(posedge clk)` with active-low reset `rst_n`.
//   * [if.handshake] A grant on bit `i` is accepted when `(rst_n === 1'b1) &&
//     gnt[i] && ready`.
//   * [if.isolation] Declares zero nested classes inside the interface so
//     multi-instance parameterization remains isolated across simulators.
//
//------------------------------------------------------------------------------
interface std_arb_if #(
  parameter int unsigned N = 32'd4
) (
  input logic clk,
  input logic rst_n
);
  timeunit 1ns;
  timeprecision 1ps;

  logic [N-1:0] req;
  logic [N-1:0] gnt;
  logic         ready;

endinterface : std_arb_if

`endif // STD_ARB_IF_SV
