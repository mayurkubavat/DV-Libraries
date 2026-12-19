//------------------------------------------------------------------------------
//
// PACKAGE: std_arb_pkg
//
// Reusable SystemVerilog and UVM arbiter verification package providing
// cycle-accurate round-robin, strict-priority, and weighted round-robin
// prediction (<std_arb_ref>), grant sequence items (<std_arb_item>), and
// passive safety, fairness, and starvation monitoring (<std_arb_monitor>).
// Pair with <std_arb_if> compiled prior to this package.
//
// CONTRACT
//   See <std_arb_types.svh> for the normative clause list.
//
//------------------------------------------------------------------------------

`ifndef STD_ARB_PKG_SV
`define STD_ARB_PKG_SV

package std_arb_pkg;

  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "std_arb_types.svh"
  `include "std_arb_item.svh"
  `include "std_arb_ref.svh"
  `include "std_arb_monitor.svh"

endpackage : std_arb_pkg

`endif // STD_ARB_PKG_SV
