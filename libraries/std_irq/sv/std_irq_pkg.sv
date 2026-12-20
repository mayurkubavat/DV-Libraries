//------------------------------------------------------------------------------
//
// PACKAGE: std_irq_pkg
//
// Reusable SystemVerilog and UVM interrupt controller verification package
// providing cycle-accurate sticky W1C/W1S and raw-level status prediction
// (<std_irq_ref>), interrupt lifecycle sequence items (<std_irq_item>), and
// passive W1C race, mask, output aggregation, and ISR latency monitoring
// (<std_irq_monitor>). Pair with <std_irq_if> compiled prior to this package.
//
// CONTRACT
//   See <std_irq_types.svh> for the normative clause list.
//
//------------------------------------------------------------------------------

`ifndef STD_IRQ_PKG_SV
`define STD_IRQ_PKG_SV

package std_irq_pkg;

  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "std_irq_types.svh"
  `include "std_irq_item.svh"
  `include "std_irq_ref.svh"
  `include "std_irq_monitor.svh"

endpackage : std_irq_pkg

`endif // STD_IRQ_PKG_SV
