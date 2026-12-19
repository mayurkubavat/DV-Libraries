//------------------------------------------------------------------------------
//
// PACKAGE: std_uvm_plusarg_pkg
//
// Typed command-line plusarg reader, registry, spell-checker, and reporter
// built on standard UVM command-line services without custom meta-switches.
//
// CONTRACT
//   See <std_uvm_plusarg_types.svh> for the normative clause list.
//
//------------------------------------------------------------------------------

package std_uvm_plusarg_pkg;

  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  `include "std_uvm_plusarg_types.svh"
  `include "std_uvm_plusarg.svh"
  `include "std_uvm_plusarg_enum.svh"

endpackage : std_uvm_plusarg_pkg
