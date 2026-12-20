//------------------------------------------------------------------------------
//
// PACKAGE: std_cdc_pkg
//
// Reusable SystemVerilog and UVM Clock-Domain Crossing (CDC) verification
// package providing single-bit and Gray-coded bus synchronizer monitoring
// (<std_cdc_sync_monitor>), 4-phase and 2-phase Multi-Cycle Path (MCP)
// handshake and payload-stability monitoring (<std_cdc_mcp_monitor>), and
// crossing sequence/analysis items (<std_cdc_item>). Pair with
// <std_cdc_sync_if> and <std_cdc_mcp_if> compiled prior to this package.
//
// CONTRACT
//   See <std_cdc_types.svh> for the normative clause list.
//
//------------------------------------------------------------------------------

`ifndef STD_CDC_PKG_SV
`define STD_CDC_PKG_SV

package std_cdc_pkg;

  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "std_cdc_types.svh"
  `include "std_cdc_item.svh"
  `include "std_cdc_sync_monitor.svh"
  `include "std_cdc_mcp_monitor.svh"

endpackage : std_cdc_pkg

`endif // STD_CDC_PKG_SV
