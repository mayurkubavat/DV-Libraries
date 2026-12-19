//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Stimulus Builder (seq-stimulus-builder) — Recommended AFTER implementation demonstrating UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: pkt_builder records what the test states, and build() turns the record into one
// randomize() with block. KEY MOVE marks the recorded intents, the chainable setters, the
// guarded constraints and the call site. A field no setter names stays random. See README.
class pkt_item extends uvm_sequence_item;
  `uvm_object_utils(pkt_item)
  rand int size; rand bit vlan; rand bit crc_ok; rand bit prio;
  constraint c_size { size inside {[64:9216]}; }
  // Function: new
  //
  // Constructs `pkt_item`.
  function new(string name = "pkt_item"); super.new(name); endfunction : new
endclass : pkt_item
//----------------------------------------------------------------------------
// Class: pkt_builder
//
// Stimulus Builder (seq-stimulus-builder) reference class `pkt_builder`.
//----------------------------------------------------------------------------
class pkt_builder extends uvm_object;
  `uvm_object_utils(pkt_builder)
  // KEY MOVE: one has_/want_ pair per settable field is the whole recorded state. A has_ bit
  // still 0 at build() time means the test said nothing about that field.
  local bit has_size = 0; local int want_size = 64;
  local bit has_vlan = 0; local bit want_vlan = 0;
  local bit has_crc = 0;  local bit want_crc = 1;
  // Function: new
  //
  // Constructs `pkt_builder`.
  function new(string name = "pkt_builder"); super.new(name); endfunction : new
  // Function: start
  //
  // Executes `start`.
  static function pkt_builder start(); return pkt_builder::type_id::create("b"); endfunction : start
  // KEY MOVE: three chainable setters, not twelve make_ functions. Each returns this, whose type
  // is the class itself, so the call site chains. A fourth settable field costs one pair, one
  // setter and one guard.
  function pkt_builder size(int n); has_size = 1; want_size = n; return this; endfunction : size
  // Function: vlan
  //
  // Executes `vlan`.
  function pkt_builder vlan(bit v); has_vlan = 1; want_vlan = v; return this; endfunction : vlan
  // Function: bad_crc
  //
  // Executes `bad_crc`.
  function pkt_builder bad_crc(); has_crc = 1; want_crc = 0; return this; endfunction : bad_crc
  // Function: build
  //
  // Executes `build`.
  function pkt_item build();
    int ok;
    pkt_item it = pkt_item::type_id::create("it");
    // KEY MOVE: one guarded constraint per recorded intent, assembled into a single inline
    // block. An unstated field is not named here, so the item's own constraints and the solver
    // decide it. In a with block size, vlan and crc_ok resolve to the item's fields, want_* here.
    ok = it.randomize() with { if (has_size) size == want_size;
                               if (has_vlan) vlan == want_vlan;
                               if (has_crc)  crc_ok == want_crc; };
    if (ok == 0) `uvm_fatal("BLD", "pkt_item randomize failed")
    return it;
  endfunction
endclass : pkt_builder
//----------------------------------------------------------------------------
// Class: pkt_seq
//
// Stimulus Builder (seq-stimulus-builder) reference class `pkt_seq`.
//----------------------------------------------------------------------------
class pkt_seq extends uvm_sequence#(pkt_item);
  `uvm_object_utils(pkt_seq)
  pkt_item sent[$];
  // Function: new
  //
  // Constructs `pkt_seq`.
  function new(string name = "pkt_seq"); super.new(name); endfunction : new
  // Task: body
  //
  // Executes `body`.
  task body();   // KEY MOVE: each call site names the fields its packet depends on and no others
    sent.push_back(pkt_builder::start().size(64).vlan(1).bad_crc().build());
    sent.push_back(pkt_builder::start().size(9000).build());   // vlan, crc_ok and prio stay random
  endtask
endclass : pkt_seq
//----------------------------------------------------------------------------
// Class: pkt_test
//
// Stimulus Builder (seq-stimulus-builder) reference class `pkt_test`.
//----------------------------------------------------------------------------
class pkt_test extends uvm_test;
  `uvm_component_utils(pkt_test)
  pkt_seq seq;
  // Function: new
  //
  // Constructs `pkt_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase); super.build_phase(phase);
    seq = pkt_seq::type_id::create("seq"); endfunction
  // Task: run_phase
  //
  // UVM `run_phase` hook.
  task run_phase(uvm_phase phase); seq.body(); endtask : run_phase
endclass : pkt_test
