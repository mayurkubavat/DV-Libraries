//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Constraint Policy Object (fnd-constraint-policy) — AFTER example.
// One transaction type holds optional `rand` policy handles; tests compose any
// subset of constraints at runtime while keeping a single factory item type.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: fnd_constraint_policy_pkg
//
// Runtime constraint layering via composable randomization policy objects.
//------------------------------------------------------------------------------
package fnd_constraint_policy_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: bus_policy
  //
  // Abstract base class for composable randomization policy objects.
  //----------------------------------------------------------------------------
  virtual class bus_policy extends uvm_object;
    // Function: new
    //
    // Constructs a `bus_policy`.
    function new(string name = "bus_policy");
      super.new(name);
    endfunction : new
  endclass : bus_policy

  //----------------------------------------------------------------------------
  // Class: aligned_policy
  //
  // Randomization policy constraining address `a` to 4-byte alignment.
  //----------------------------------------------------------------------------
  class aligned_policy extends bus_policy;
    `uvm_object_utils(aligned_policy)

    rand bit [31:0] a;

    constraint aligned_c {
      a[1:0] == 2'b00;
    }

    // Function: new
    //
    // Constructs `aligned_policy`.
    function new(string name = "aligned_policy");
      super.new(name);
    endfunction : new
  endclass : aligned_policy

  //----------------------------------------------------------------------------
  // Class: short_burst_policy
  //
  // Randomization policy restricting burst length `l` to `[1:8]`.
  //----------------------------------------------------------------------------
  class short_burst_policy extends bus_policy;
    `uvm_object_utils(short_burst_policy)

    rand int unsigned l;

    constraint short_burst_c {
      l inside {[32'd1 : 32'd8]};
    }

    // Function: new
    //
    // Constructs `short_burst_policy`.
    function new(string name = "short_burst_policy");
      super.new(name);
    endfunction : new
  endclass : short_burst_policy

  //----------------------------------------------------------------------------
  // Class: no_err_policy
  //
  // Randomization policy forcing error flag `e` to `0`.
  //----------------------------------------------------------------------------
  class no_err_policy extends bus_policy;
    `uvm_object_utils(no_err_policy)

    rand bit e;

    constraint no_err_c {
      e == 1'b0;
    }

    // Function: new
    //
    // Constructs `no_err_policy`.
    function new(string name = "no_err_policy");
      super.new(name);
    endfunction : new
  endclass : no_err_policy

  //----------------------------------------------------------------------------
  // Class: bus_item
  //
  // Single bus transaction type accepting optional attached policy handles via
  // conditional tie constraints.
  //----------------------------------------------------------------------------
  class bus_item extends uvm_sequence_item;
    `uvm_object_utils(bus_item)

    rand bit [31:0]         addr;
    rand int unsigned       len;
    rand bit                err;
    rand aligned_policy     p_al;
    rand short_burst_policy p_sb;
    rand no_err_policy      p_ne;

    constraint len_bounds_c {
      len inside {[32'd1 : 32'd64]};
    }

    constraint tie_aligned_c {
      if (p_al != null) addr == p_al.a;
    }

    constraint tie_short_burst_c {
      if (p_sb != null) len == p_sb.l;
    }

    constraint tie_no_err_c {
      if (p_ne != null) err == p_ne.e;
    }

    // Function: new
    //
    // Constructs a `bus_item`.
    function new(string name = "bus_item");
      super.new(name);
    endfunction : new

    // Function: do_copy
    //
    // Copies `addr`, `len`, and `err` from ~rhs~.
    virtual function void do_copy(uvm_object rhs);
      bus_item rhs_t;
      super.do_copy(rhs);
      if ($cast(rhs_t, rhs)) begin
        addr = rhs_t.addr;
        len  = rhs_t.len;
        err  = rhs_t.err;
      end
    endfunction : do_copy

    // Function: do_compare
    //
    // Compares `addr`, `len`, and `err` against ~rhs~.
    virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
      bus_item rhs_t;
      if (!$cast(rhs_t, rhs)) begin
        return 1'b0;
      end
      return super.do_compare(rhs, comparer) &&
             (addr == rhs_t.addr) && (len == rhs_t.len) && (err == rhs_t.err);
    endfunction : do_compare

    // Function: convert2string
    //
    // Formats `addr`, `len`, and `err` for logging.
    virtual function string convert2string();
      return $sformatf("addr=0x%08h len=%0d err=%0b", addr, len, err);
    endfunction : convert2string
  endclass : bus_item

  //----------------------------------------------------------------------------
  // Class: bus_test
  //
  // Test attaching two orthogonal constraint policies (`p_al` and `p_sb`) while
  // leaving `p_ne` detached so `err` stays unconstrained.
  //----------------------------------------------------------------------------
  class bus_test extends uvm_test;
    `uvm_component_utils(bus_test)

    bus_item it;

    // Function: new
    //
    // Constructs `bus_test` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Task: run_phase
    //
    // Attaches aligned and short-burst policies and randomizes `it`.
    virtual task run_phase(uvm_phase phase);
      super.run_phase(phase);
      it      = bus_item::type_id::create("it");
      it.p_al = aligned_policy::type_id::create("p_al");
      it.p_sb = short_burst_policy::type_id::create("p_sb");
      if (it.randomize() == 0) begin
        `uvm_fatal("RAND", "bus_item randomize failed")
      end
    endtask : run_phase
  endclass : bus_test
endpackage : fnd_constraint_policy_pkg
