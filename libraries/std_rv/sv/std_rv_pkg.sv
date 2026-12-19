//------------------------------------------------------------------------------
//
// PACKAGE: std_rv_pkg
//
// Parameterized SV-2012 UVM ready/valid verification agent library providing
// typed sequence items (<std_rv_item>), role and stall configuration
// (<std_rv_cfg>), reset-aware source and sink drivers (<std_rv_source_driver>,
// <std_rv_sink_driver>), protocol-checking monitor with <std_uvm_heartbeat>
// integration (<std_rv_monitor>), and unified agent (<std_rv_agent>).
//
// CONTRACT
//   See <std_rv_types.svh> for the normative clause list.
//
//------------------------------------------------------------------------------

`ifndef STD_RV_PKG_SV
`define STD_RV_PKG_SV

package std_rv_pkg;

  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "std_rv_types.svh"
  `include "std_rv_item.svh"
  `include "std_rv_cfg.svh"
  `include "std_rv_source_driver.svh"
  `include "std_rv_sink_driver.svh"
  `include "std_rv_monitor.svh"
  `include "std_rv_agent.svh"

endpackage : std_rv_pkg

`endif // STD_RV_PKG_SV
