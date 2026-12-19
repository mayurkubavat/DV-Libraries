//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Constraint Policy Object (fnd-constraint-policy) — Recommended AFTER implementation demonstrating UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: one item type. Each constraint variant is an object the item holds,
// so a test combines any subset of them at run time, and the factory still
// sees the single type bus_item however the test was configured.
// The abstract base is the only policy type bus_item would have to name if it
// held a collection. It carries no factory registration, because the stub's
// registry constructs the type it registers and an abstract class cannot be
// constructed.
virtual class bus_policy extends uvm_object;
  // Function: new
  //
  // Constructs `bus_policy`.
  function new(string name = "bus_policy"); super.new(name); endfunction : new
endclass : bus_policy
// Each policy owns the rand fields its constraint talks about, so the
// constraint text lives in one class and nothing inherits to reach it.
class aligned_policy extends bus_policy;
  `uvm_object_utils(aligned_policy)
  rand bit [31:0] a;
  constraint c_al { a[1:0] == 2'b00; }
  // Function: new
  //
  // Constructs `aligned_policy`.
  function new(string name = "aligned_policy"); super.new(name); endfunction : new
endclass : aligned_policy
//----------------------------------------------------------------------------
// Class: short_burst_policy
//
// Constraint Policy Object (fnd-constraint-policy) reference class `short_burst_policy`.
//----------------------------------------------------------------------------
class short_burst_policy extends bus_policy;
  `uvm_object_utils(short_burst_policy)
  rand int unsigned l;
  constraint c_sb { l inside {[1:8]}; }
  // Function: new
  //
  // Constructs `short_burst_policy`.
  function new(string name = "short_burst_policy"); super.new(name); endfunction : new
endclass : short_burst_policy
//----------------------------------------------------------------------------
// Class: no_err_policy
//
// Constraint Policy Object (fnd-constraint-policy) reference class `no_err_policy`.
//----------------------------------------------------------------------------
class no_err_policy extends bus_policy;
  `uvm_object_utils(no_err_policy)
  rand bit e;
  constraint c_ne { e == 1'b0; }
  // Function: new
  //
  // Constructs `no_err_policy`.
  function new(string name = "no_err_policy"); super.new(name); endfunction : new
endclass : no_err_policy
//----------------------------------------------------------------------------
// Class: bus_item
//
// Constraint Policy Object (fnd-constraint-policy) reference class `bus_item`.
//----------------------------------------------------------------------------
class bus_item extends uvm_sequence_item;
  `uvm_object_utils(bus_item)
  rand bit [31:0] addr; rand int unsigned len; rand bit err;
  // The key move: a constraint variant is a handle, not a base class. A rand
  // object handle is randomized with its container, so attaching a policy adds
  // that policy's constraints to this item's next randomize() call.
  rand aligned_policy     p_al;
  rand short_burst_policy p_sb;
  rand no_err_policy      p_ne;
  constraint c_len { len inside {[1:64]}; }
  // One tie constraint per field a policy may govern. A detached policy is a
  // null handle, which ties nothing and contributes nothing. No policy replaces
  // c_len, so the item's own bound holds whether or not p_sb is attached.
  constraint c_tie_al { if (p_al != null) addr == p_al.a; }
  constraint c_tie_sb { if (p_sb != null) len  == p_sb.l; }
  constraint c_tie_ne { if (p_ne != null) err  == p_ne.e; }
  // Function: new
  //
  // Constructs `bus_item`.
  function new(string name = "bus_item"); super.new(name); endfunction : new
endclass : bus_item
//----------------------------------------------------------------------------
// Class: bus_test
//
// Constraint Policy Object (fnd-constraint-policy) reference class `bus_test`.
//----------------------------------------------------------------------------
class bus_test extends uvm_test;
  `uvm_component_utils(bus_test)
  bus_item it;
  // Function: new
  //
  // Constructs `bus_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Task: run_phase
  //
  // UVM `run_phase` hook.
  virtual task run_phase(uvm_phase phase);
    it = bus_item::type_id::create("it");
    // The combination is data. This test wants aligned short bursts and does
    // not care about errors, so it attaches two policies and leaves p_ne null,
    // which leaves err free. Another test attaches another subset of the three,
    // and none of the seven non-empty subsets needs a type of its own.
    it.p_al = aligned_policy::type_id::create("p_al");
    it.p_sb = short_burst_policy::type_id::create("p_sb");
    // randomize() returns an int, so compare it rather than negate it.
    if (it.randomize() == 0) `uvm_fatal("RAND", "bus_item randomize failed")
  endtask
endclass : bus_test
