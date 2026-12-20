//------------------------------------------------------------------------------
//
// PACKAGE: std_fifo_pkg
//
// Reusable SystemVerilog and UVM synchronous FIFO verification package
// providing cycle-accurate golden queue and watermark prediction
// (<std_fifo_ref>), popped transaction items (<std_fifo_item>), and passive
// overflow, underflow, flag, FWFT/registered data, and end-of-test drain
// monitoring (<std_fifo_monitor>). Pair with <std_fifo_if> compiled prior to
// this package.
//
// CONTRACT
//   See <std_fifo_types.svh> for the normative clause list.
//
//------------------------------------------------------------------------------

`ifndef STD_FIFO_PKG_SV
`define STD_FIFO_PKG_SV

package std_fifo_pkg;

  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "std_fifo_types.svh"
  `include "std_fifo_item.svh"
  `include "std_fifo_ref.svh"
  `include "std_fifo_monitor.svh"

endpackage : std_fifo_pkg

`endif // STD_FIFO_PKG_SV
