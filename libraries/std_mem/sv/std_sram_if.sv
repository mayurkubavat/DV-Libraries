`ifndef STD_SRAM_IF_SV
`define STD_SRAM_IF_SV

//------------------------------------------------------------------------------
//
// INTERFACE: std_sram_if
//
// Parameterized synchronous dual-port SRAM pin interface connecting Port A
// (`a_en`, `a_we`, `a_addr`, `a_wdata`, `a_wstrb`, `a_rdata`) and Port B
// (`b_en`, `b_we`, `b_addr`, `b_wdata`, `b_wstrb`, `b_rdata`) to
// <std_sram_monitor #(ADDR_W, DATA_W, STRB_W)>. Models `1RW` (Port A read/write,
// Port B tied idle), `1R1W` (Port A write-only, Port B read-only), and `2RW`
// (both ports read/write) macros through a single uniform pin bundle.
//
// Example:
//| std_sram_if #(.ADDR_W(32'd12), .DATA_W(32'd64), .STRB_W(32'd8)) u_sram_if (
//|   .clk   (clk),
//|   .rst_n (rst_n)
//| );
//| assign u_sram_if.a_en    = sram_en;
//| assign u_sram_if.a_we    = sram_we;
//| assign u_sram_if.a_addr  = sram_addr;
//| assign u_sram_if.a_wdata = sram_wdata;
//| assign u_sram_if.a_wstrb = sram_wstrb;
//| assign u_sram_if.a_rdata = sram_rdata;
//| assign u_sram_if.b_en    = 1'b0;
//
// CONTRACT
//   * [if.pins] Exposes Port A and Port B synchronous SRAM command, byte-strobe,
//     write-data, and read-data signals sampled on `@(posedge clk)` with
//     active-low reset `rst_n`.
//   * [if.roles] Supports `STD_SRAM_1RW` (Port A active, `b_en === 1'b0`),
//     `STD_SRAM_1R1W` (Port A write with `a_we === 1'b1`, Port B read with
//     `b_we === 1'b0`), and `STD_SRAM_2RW` (independent read/write on both).
//   * [if.isolation] Declares zero nested classes inside the interface so
//     multi-instance parameterization remains isolated across simulators.
//
//------------------------------------------------------------------------------
interface std_sram_if #(
  parameter int unsigned ADDR_W = 32'd12,
  parameter int unsigned DATA_W = 32'd64,
  parameter int unsigned STRB_W = (DATA_W / 32'd8)
) (
  input logic clk,
  input logic rst_n
);
  timeunit 1ns;
  timeprecision 1ps;

  logic              a_en;
  logic              a_we;
  logic [ADDR_W-1:0] a_addr;
  logic [DATA_W-1:0] a_wdata;
  logic [STRB_W-1:0] a_wstrb;
  logic [DATA_W-1:0] a_rdata;

  logic              b_en;
  logic              b_we;
  logic [ADDR_W-1:0] b_addr;
  logic [DATA_W-1:0] b_wdata;
  logic [STRB_W-1:0] b_wstrb;
  logic [DATA_W-1:0] b_rdata;

endinterface : std_sram_if

`endif // STD_SRAM_IF_SV
