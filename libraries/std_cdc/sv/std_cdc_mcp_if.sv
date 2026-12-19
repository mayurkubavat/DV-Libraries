`ifndef STD_CDC_MCP_IF_SV
`define STD_CDC_MCP_IF_SV

//------------------------------------------------------------------------------
//
// INTERFACE: std_cdc_mcp_if
//
// Parameterized dual-clock Multi-Cycle Path (MCP) handshake interface connecting
// source-domain launch signals (`src_req`, `src_data`, `src_ack` in `src_clk`)
// and destination-domain capture signals (`dst_req`, `dst_ack`, `dst_load`,
// `dst_data` in `dst_clk`) to <std_cdc_mcp_monitor #(W)>.
//
// Example:
//| std_cdc_mcp_if #(.W(32'd32)) u_mcp_if (
//|   .src_clk   (src_clk),
//|   .src_rst_n (src_rst_n),
//|   .dst_clk   (dst_clk),
//|   .dst_rst_n (dst_rst_n)
//| );
//
// CONTRACT
//   * [mcp_if.src_pins] Exposes `src_req`, `W`-bit `src_data`, and synchronized
//     return `src_ack` sampled in `src_clk` with active-low `src_rst_n`.
//   * [mcp_if.dst_pins] Exposes synchronized `dst_req`, return `dst_ack`,
//     1-cycle capture qualifier `dst_load`, and `W`-bit captured payload
//     `dst_data` sampled in `dst_clk` with active-low `dst_rst_n`.
//   * [mcp_if.capture] When `(dst_rst_n === 1'b1) && (dst_load === 1'b1)` on
//     `@(posedge dst_clk)`, `src_data` must hold the launched payload and
//     `dst_data` latches that payload on that clock edge.
//   * [mcp_if.isolation] Declares zero nested classes inside the interface so
//     multi-instance parameterization remains isolated across simulators.
//
//------------------------------------------------------------------------------
interface std_cdc_mcp_if #(
  parameter int unsigned W = 32'd32
) (
  input logic src_clk,
  input logic src_rst_n,
  input logic dst_clk,
  input logic dst_rst_n
);
  timeunit 1ns;
  timeprecision 1ps;

  logic         src_req;
  logic [W-1:0] src_data;
  logic         src_ack;
  logic         dst_req;
  logic         dst_ack;
  logic         dst_load;
  logic [W-1:0] dst_data;

endinterface : std_cdc_mcp_if

`endif // STD_CDC_MCP_IF_SV
