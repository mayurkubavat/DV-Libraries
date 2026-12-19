//------------------------------------------------------------------------------
//
// PACKAGE: std_uvm_probe_pkg
//
// Zero-VPI typed whitebox RTL signal probing, hierarchical glob discovery,
// event-driven clock-edge waits, and optional UVM analysis-port streaming.
// Pair with <std_uvm_probe_if> via SystemVerilog `bind` in a simulation-only
// filelist.
//
// CONTRACT
//   See <std_uvm_probe_types.svh> for the normative clause list.
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_PROBE_PKG_SV
`define STD_UVM_PROBE_PKG_SV

package std_uvm_probe_pkg;

  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "std_uvm_probe_types.svh"
  `include "std_uvm_probe_item.svh"
  `include "std_uvm_probe_base.svh"
  `include "std_uvm_probe_registry.svh"
  `include "std_uvm_probe.svh"

endpackage : std_uvm_probe_pkg

`endif // STD_UVM_PROBE_PKG_SV
