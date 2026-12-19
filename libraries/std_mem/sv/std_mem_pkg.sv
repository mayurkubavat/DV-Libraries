//------------------------------------------------------------------------------
//
// PACKAGE: std_mem_pkg
//
// Reusable SystemVerilog and UVM memory verification package providing sparse
// 64-bit word-indexed associative reference storage (<std_mem_model>), memory
// transaction items (<std_mem_item>), and cycle-accurate synchronous `1RW`,
// `1R1W`, and `2RW` SRAM protocol and data-integrity monitoring
// (<std_sram_monitor>). Pair with <std_sram_if> compiled prior to this package.
//
// CONTRACT
//   See <std_mem_types.svh> for the normative clause list.
//
//------------------------------------------------------------------------------

`ifndef STD_MEM_PKG_SV
`define STD_MEM_PKG_SV

package std_mem_pkg;

  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "std_mem_types.svh"
  `include "std_mem_item.svh"
  `include "std_mem_model.svh"
  `include "std_sram_monitor.svh"

endpackage : std_mem_pkg

`endif // STD_MEM_PKG_SV
