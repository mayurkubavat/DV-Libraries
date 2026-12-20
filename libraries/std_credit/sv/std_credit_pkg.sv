//------------------------------------------------------------------------------
// File: std_credit_pkg.sv
// Project: std_credit
// Description: Top-level SystemVerilog UVM credit verification package.
//------------------------------------------------------------------------------
//
// Title: Standard Credit Verification Package (std_credit_pkg)
//
// Pure SystemVerilog + UVM BCL package providing single-pool (<std_credit_pool>),
// multi-VC dedicated+shared (<std_credit_vc_pool>), and UVM phase-integrated
// (<std_credit_monitor>) credit flow-control checking and utilization telemetry
// with zero DPI/C dependencies.
//
// CONTRACT
//   * [credit.pkg] Exports <std_credit_state_e>, <std_credit_pool>,
//     <std_credit_vc_pool>, and <std_credit_monitor> with zero runtime plusarg
//     switches and zero external C/DPI libraries.
//------------------------------------------------------------------------------

`ifndef STD_CREDIT_PKG_SV
`define STD_CREDIT_PKG_SV

package std_credit_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "std_credit_types.svh"
  `include "std_credit_pool.svh"
  `include "std_credit_vc_pool.svh"
  `include "std_credit_monitor.svh"

endpackage : std_credit_pkg

`endif
