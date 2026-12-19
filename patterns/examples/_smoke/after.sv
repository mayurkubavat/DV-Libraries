//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Smoke-check target example for the pattern catalog example harness.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: smoke_after_pkg
//
// Minimal smoke-test package verifying parser and linter wiring.
//------------------------------------------------------------------------------
package smoke_after_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: smoke_cfg
  //
  // Minimal smoke-test configuration object.
  //----------------------------------------------------------------------------
  class smoke_cfg extends uvm_object;
    `uvm_object_utils(smoke_cfg)

    int unsigned depth = 32'd4;

    // Function: new
    //
    // Constructs `smoke_cfg`.
    function new(string name = "smoke_cfg");
      super.new(name);
    endfunction : new
  endclass : smoke_cfg
endpackage : smoke_after_pkg
