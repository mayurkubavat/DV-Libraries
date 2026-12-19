`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: pkt_builder records what the test states, and build() turns the record into one
// randomize() with block. KEY MOVE marks the recorded intents, the chainable setters, the
// guarded constraints and the call site. A field no setter names stays random. See README.
class pkt_item extends uvm_sequence_item;
  `uvm_object_utils(pkt_item)
  rand int size; rand bit vlan; rand bit crc_ok; rand bit prio;
  constraint c_size { size inside {[64:9216]}; }
  function new(string name = "pkt_item"); super.new(name); endfunction
endclass
class pkt_builder extends uvm_object;
  `uvm_object_utils(pkt_builder)
  // KEY MOVE: one has_/want_ pair per settable field is the whole recorded state. A has_ bit
  // still 0 at build() time means the test said nothing about that field.
  local bit has_size = 0; local int want_size = 64;
  local bit has_vlan = 0; local bit want_vlan = 0;
  local bit has_crc = 0;  local bit want_crc = 1;
  function new(string name = "pkt_builder"); super.new(name); endfunction
  static function pkt_builder start(); return pkt_builder::type_id::create("b"); endfunction
  // KEY MOVE: three chainable setters, not twelve make_ functions. Each returns this, whose type
  // is the class itself, so the call site chains. A fourth settable field costs one pair, one
  // setter and one guard.
  function pkt_builder size(int n); has_size = 1; want_size = n; return this; endfunction
  function pkt_builder vlan(bit v); has_vlan = 1; want_vlan = v; return this; endfunction
  function pkt_builder bad_crc(); has_crc = 1; want_crc = 0; return this; endfunction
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
endclass
class pkt_seq extends uvm_sequence#(pkt_item);
  `uvm_object_utils(pkt_seq)
  pkt_item sent[$];
  function new(string name = "pkt_seq"); super.new(name); endfunction
  task body();   // KEY MOVE: each call site names the fields its packet depends on and no others
    sent.push_back(pkt_builder::start().size(64).vlan(1).bad_crc().build());
    sent.push_back(pkt_builder::start().size(9000).build());   // vlan, crc_ok and prio stay random
  endtask
endclass
class pkt_test extends uvm_test;
  `uvm_component_utils(pkt_test)
  pkt_seq seq;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase); super.build_phase(phase);
    seq = pkt_seq::type_id::create("seq"); endfunction
  task run_phase(uvm_phase phase); seq.body(); endtask
endclass
