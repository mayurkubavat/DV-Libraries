//------------------------------------------------------------------------------
//
// PACKAGE: std_tag_pkg
//
// Reusable SystemVerilog and UVM transaction tag management and reorder-buffer
// verification package providing event-driven driver tag allocation
// (<std_tag_pool>) and typed monitor/scoreboard in-flight tracking
// (<std_rob_tracker>).
//
// CONTRACT
//   See <std_tag_types.svh> for the normative clause list.
//
//------------------------------------------------------------------------------

`ifndef STD_TAG_PKG_SV
`define STD_TAG_PKG_SV

package std_tag_pkg;

  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "std_tag_types.svh"
  `include "std_tag_pool.svh"
  `include "std_rob_tracker.svh"

endpackage : std_tag_pkg

`endif // STD_TAG_PKG_SV
