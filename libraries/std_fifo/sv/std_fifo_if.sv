`ifndef STD_FIFO_IF_SV
`define STD_FIFO_IF_SV

//------------------------------------------------------------------------------
//
// INTERFACE: std_fifo_if
//
// Parameterized synchronous FIFO pin interface connecting typed write/read data
// ports (`push`, `push_data`, `pop`, `pop_data`) and occupancy flags (`full`,
// `empty`, `almost_full`, `almost_empty`, `count`) to <std_fifo_monitor>.
//
// Example:
//| std_fifo_if #(.T(logic [31:0]), .DEPTH(32'd8)) u_fifo_if (
//|   .clk   (clk),
//|   .rst_n (rst_n)
//| );
//| assign u_fifo_if.push      = fifo_push;
//| assign u_fifo_if.push_data = fifo_wdata;
//| assign u_fifo_if.pop       = fifo_pop;
//| assign u_fifo_if.pop_data  = fifo_rdata;
//| assign u_fifo_if.full      = fifo_full;
//| assign u_fifo_if.empty     = fifo_empty;
//
// CONTRACT
//   * [if.pins] Exposes `push`, `push_data`, `pop`, `pop_data`, `full`, `empty`,
//     `almost_full`, `almost_empty`, and `CNT_W`-bit `count` sampled on
//     `@(posedge clk)` with active-low synchronous reset `rst_n`.
//   * [if.handshake] A push is accepted out of reset when `push === 1'b1` and
//     `!full` (or `allow_full_push_pop && pop`); a pop is accepted when
//     `pop === 1'b1` and `!empty` (or `allow_empty_bypass && push`).
//   * [if.isolation] Declares zero nested classes inside the interface so
//     multi-instance type/depth parameterization remains isolated in Verilator.
//
//------------------------------------------------------------------------------
interface std_fifo_if #(
  parameter type         T     = logic [31:0],
  parameter int unsigned DEPTH = 32'd16,
  parameter int unsigned CNT_W = $clog2(DEPTH + 1)
) (
  input logic clk,
  input logic rst_n
);
  timeunit 1ns;
  timeprecision 1ps;

  logic             push;
  T                 push_data;
  logic             pop;
  T                 pop_data;
  logic             full;
  logic             empty;
  logic             almost_full;
  logic             almost_empty;
  logic [CNT_W-1:0] count;

endinterface : std_fifo_if

`endif // STD_FIFO_IF_SV
