//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Stimulus Builder (seq-stimulus-builder) — AFTER example.
// <pkt_builder> records stated field intents via fluent setters and builds one
// guarded `randomize() with` block, leaving unstated fields unconstrained.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: seq_stimulus_builder_pkg
//
// Fluent intent-recording stimulus builder pattern example.
//------------------------------------------------------------------------------
package seq_stimulus_builder_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: pkt_item
  //
  // Ethernet-style packet item with bounded `size` and random metadata fields.
  //----------------------------------------------------------------------------
  class pkt_item extends uvm_sequence_item;
    `uvm_object_utils(pkt_item)

    rand int size;
    rand bit vlan;
    rand bit crc_ok;
    rand bit prio;

    constraint size_bounds_c {
      size inside {[32'sd64 : 32'sd9216]};
    }

    // Function: new
    //
    // Constructs a `pkt_item`.
    function new(string name = "pkt_item");
      super.new(name);
    endfunction : new

    // Function: do_copy
    //
    // Copies `size`, `vlan`, `crc_ok`, and `prio` from ~rhs~.
    virtual function void do_copy(uvm_object rhs);
      pkt_item rhs_t;
      super.do_copy(rhs);
      if ($cast(rhs_t, rhs)) begin
        size   = rhs_t.size;
        vlan   = rhs_t.vlan;
        crc_ok = rhs_t.crc_ok;
        prio   = rhs_t.prio;
      end
    endfunction : do_copy

    // Function: do_compare
    //
    // Compares `size`, `vlan`, `crc_ok`, and `prio` against ~rhs~.
    virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
      pkt_item rhs_t;
      if (!$cast(rhs_t, rhs)) begin
        return 1'b0;
      end
      return super.do_compare(rhs, comparer) &&
             (size == rhs_t.size) && (vlan == rhs_t.vlan) &&
             (crc_ok == rhs_t.crc_ok) && (prio == rhs_t.prio);
    endfunction : do_compare

    // Function: convert2string
    //
    // Formats packet fields for diagnostic logs.
    virtual function string convert2string();
      return $sformatf("size=%0d vlan=%0b crc_ok=%0b prio=%0b", size, vlan, crc_ok, prio);
    endfunction : convert2string
  endclass : pkt_item

  //----------------------------------------------------------------------------
  // Class: pkt_builder
  //
  // Fluent builder recording stated intents (`m_has_*` / `m_want_*`) and
  // emitting a randomized <pkt_item> with unstated fields kept random.
  //----------------------------------------------------------------------------
  class pkt_builder extends uvm_object;
    `uvm_object_utils(pkt_builder)

    local bit m_has_size  = 1'b0;
    local int m_want_size = 32'sd64;
    local bit m_has_vlan  = 1'b0;
    local bit m_want_vlan = 1'b0;
    local bit m_has_crc   = 1'b0;
    local bit m_want_crc  = 1'b1;

    // Function: new
    //
    // Constructs a `pkt_builder`.
    function new(string name = "pkt_builder");
      super.new(name);
    endfunction : new

    // Function: start
    //
    // Factory entry point returning a fresh `pkt_builder` instance.
    static function pkt_builder start();
      return pkt_builder::type_id::create("b");
    endfunction : start

    // Function: size
    //
    // Records an explicit packet size intent ~n~ and returns `this`.
    virtual function pkt_builder size(int n);
      m_has_size  = 1'b1;
      m_want_size = n;
      return this;
    endfunction : size

    // Function: vlan
    //
    // Records an explicit VLAN tag intent ~v~ and returns `this`.
    virtual function pkt_builder vlan(bit v);
      m_has_vlan  = 1'b1;
      m_want_vlan = v;
      return this;
    endfunction : vlan

    // Function: bad_crc
    //
    // Records an explicit bad-CRC error-injection intent and returns `this`.
    virtual function pkt_builder bad_crc();
      m_has_crc  = 1'b1;
      m_want_crc = 1'b0;
      return this;
    endfunction : bad_crc

    // Function: build
    //
    // Randomizes a fresh <pkt_item> applying only recorded intent guards.
    extern virtual function pkt_item build();
  endclass : pkt_builder

  function pkt_item pkt_builder::build();
    int      ok;
    pkt_item it = pkt_item::type_id::create("it");
    ok = it.randomize() with {
      if (m_has_size) size == m_want_size;
      if (m_has_vlan) vlan == m_want_vlan;
      if (m_has_crc)  crc_ok == m_want_crc;
    };
    if (ok == 0) begin
      `uvm_fatal("BLD", "pkt_item randomize failed")
    end
    return it;
  endfunction : build

  //----------------------------------------------------------------------------
  // Class: pkt_seq
  //
  // Sequence illustrating fluent call sites naming only test-relevant fields.
  //----------------------------------------------------------------------------
  class pkt_seq extends uvm_sequence#(pkt_item);
    `uvm_object_utils(pkt_seq)

    pkt_item sent[$];

    // Function: new
    //
    // Constructs `pkt_seq`.
    function new(string name = "pkt_seq");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Generates one directed bad-CRC VLAN packet and one jumbo packet with
    // unstated fields kept random.
    virtual task body();
      sent.push_back(pkt_builder::start().size(32'sd64).vlan(1'b1).bad_crc().build());
      sent.push_back(pkt_builder::start().size(32'sd9000).build());
    endtask : body
  endclass : pkt_seq

  //----------------------------------------------------------------------------
  // Class: pkt_test
  //
  // Top-level test running `pkt_seq`.
  //----------------------------------------------------------------------------
  class pkt_test extends uvm_test;
    `uvm_component_utils(pkt_test)

    pkt_seq seq;

    // Function: new
    //
    // Constructs `pkt_test` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Constructs `seq`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      seq = pkt_seq::type_id::create("seq");
    endfunction : build_phase

    // Task: run_phase
    //
    // Executes `seq.body()`.
    virtual task run_phase(uvm_phase phase);
      super.run_phase(phase);
      seq.body();
    endtask : run_phase
  endclass : pkt_test
endpackage : seq_stimulus_builder_pkg
