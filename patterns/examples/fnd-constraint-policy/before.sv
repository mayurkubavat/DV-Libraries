//------------------------------------------------------------------------------
//
// FILE: before.sv
//
// Constraint Policy Object (fnd-constraint-policy) — Intentional BEFORE smell baseline documented with UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
//----------------------------------------------------------------------------
// Class: bus_item
//
// BEFORE: each constraint variant is a mixin, a parameterized class whose one
// parameter is the class it extends. A test that wants three of them gets a
// type built by nesting three parameterizations, and two classes in one chain
// that name a constraint block alike keep only the outer block.
//----------------------------------------------------------------------------
class bus_item extends uvm_sequence_item;
  `uvm_object_utils(bus_item)
  rand bit [31:0] addr; rand int unsigned len; rand bit err;
  constraint c_len { len inside {[1:64]}; }
  // Function: new
  //
  // Constructs `bus_item`.
  function new(string name = "bus_item"); super.new(name); endfunction
endclass
//----------------------------------------------------------------------------
// Class: aligned_mixin
//
// Anti-pattern baseline class `aligned_mixin` for Constraint Policy Object (fnd-constraint-policy).
//----------------------------------------------------------------------------
class aligned_mixin #(type BASE = bus_item) extends BASE;
  `uvm_object_param_utils(aligned_mixin#(BASE))
  constraint c_al { addr[1:0] == 2'b00; }
  // Function: new
  //
  // Constructs `aligned_mixin`.
  function new(string name = "aligned_mixin"); super.new(name); endfunction
endclass
//----------------------------------------------------------------------------
// Class: short_burst_mixin
//
// NAME COLLISION: this block is called c_len and so is bus_item's. A derived
// constraint block of the same name replaces the base block instead of adding
// to it, so the [1:64] bound is gone here and no tool reports its loss.
//----------------------------------------------------------------------------
class short_burst_mixin #(type BASE = bus_item) extends BASE;
  `uvm_object_param_utils(short_burst_mixin#(BASE))
  constraint c_len { len inside {[1:8]}; }
  // Function: new
  //
  // Constructs `short_burst_mixin`.
  function new(string name = "short_burst_mixin"); super.new(name); endfunction
endclass
//----------------------------------------------------------------------------
// Class: no_err_mixin
//
// Anti-pattern baseline class `no_err_mixin` for Constraint Policy Object (fnd-constraint-policy).
//----------------------------------------------------------------------------
class no_err_mixin #(type BASE = bus_item) extends BASE;
  `uvm_object_param_utils(no_err_mixin#(BASE))
  constraint c_ne { err == 1'b0; }
  // Function: new
  //
  // Constructs `no_err_mixin`.
  function new(string name = "no_err_mixin"); super.new(name); endfunction
endclass
//----------------------------------------------------------------------------
// Class: bus_test
//
// Anti-pattern baseline class `bus_test` for Constraint Policy Object (fnd-constraint-policy).
//----------------------------------------------------------------------------
class bus_test extends uvm_test;
  `uvm_component_utils(bus_test)
  // The combination is a type, and the nesting order is part of that type. The
  // only short name for it is this class-scoped typedef, so an override made
  // elsewhere either couples to bus_test::item_t or spells the chain out:
  //   no_err_mixin#(short_burst_mixin#(aligned_mixin#(bus_item)))::type_id
  typedef no_err_mixin#(short_burst_mixin#(aligned_mixin#(bus_item))) item_t;
  item_t it;
  // Function: new
  //
  // Constructs `bus_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual task run_phase(uvm_phase phase);
    it = item_t::type_id::create("it");
    // randomize() returns an int, so compare it rather than negate it.
    if (it.randomize() == 0) `uvm_fatal("RAND", "item randomize failed")
  endtask
endclass
// Three mixins cover seven non-empty combinations, and each one a test asks for
// is another type to spell. A fourth mixin takes that to fifteen.
