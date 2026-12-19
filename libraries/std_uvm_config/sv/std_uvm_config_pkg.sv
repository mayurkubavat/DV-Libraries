//------------------------------------------------------------------------------
//
// PACKAGE: std_uvm_config_pkg
//
// Validated UVM configuration field collector, resource bridge, typed
// config_db wrapper, and unused-resource auditor using standard UVM switches.
//
// CONTRACT
//   See <std_uvm_config_types.svh> for the normative clause list.
//
//------------------------------------------------------------------------------

package std_uvm_config_pkg;

  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_uvm_plusarg_pkg::*;
  `include "uvm_macros.svh"

  `include "std_uvm_config_types.svh"
  `include "std_uvm_config_collector.svh"
  `include "std_uvm_config.svh"
  `include "std_uvm_config_db.svh"

endpackage : std_uvm_config_pkg
