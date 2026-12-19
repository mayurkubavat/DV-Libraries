//------------------------------------------------------------------------------
//
// FILE: before.sv
//
// Layered Sequencer (seq-layered-sequencer) — Intentional BEFORE smell baseline documented with UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
//----------------------------------------------------------------------------
// Class: link_item
//
// BEFORE: one sequence spans the whole stack. big_traffic_seq.body builds a packet from a payload
// and a header, fragments it into frames with a CRC, and pushes the link bytes, and it carries
// four knobs drawn from the two protocol layers it spans. The packet header format appears in
// three places inside this one body, marked HEADER 1, 2 and 3 of 3. The byte-level driver is left
// out on both sides of this example; see README.
//----------------------------------------------------------------------------
class link_item extends uvm_sequence_item;
  `uvm_object_utils(link_item)
  bit [7:0] data; bit sop;
  // Function: new
  //
  // Constructs `link_item`.
  function new(string name = "link_item"); super.new(name); endfunction
endclass
//----------------------------------------------------------------------------
// Class: link_sequencer
//
// Anti-pattern baseline class `link_sequencer` for Layered Sequencer (seq-layered-sequencer).
//----------------------------------------------------------------------------
class link_sequencer extends uvm_sequencer#(link_item);
  `uvm_component_utils(link_sequencer)
  link_item q[$];   // the stub has no pull port, so put and get stand in for one. See README.
  // Function: new
  //
  // Constructs `link_sequencer`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  task put(link_item it); q.push_back(it); endtask
  task get(output link_item it); wait (q.size() > 0); it = q.pop_front(); endtask
endclass
//----------------------------------------------------------------------------
// Class: big_traffic_seq
//
// Anti-pattern baseline class `big_traffic_seq` for Layered Sequencer (seq-layered-sequencer).
//----------------------------------------------------------------------------
class big_traffic_seq extends uvm_sequence#(link_item);
  `uvm_object_utils(big_traffic_seq)
  // SMELL: four knobs drawn from two protocol layers, all on the one sequence.
  int unsigned n_words = 4;         // packet layer
  bit [15:0] etype = 16'h0800;      // packet layer
  int unsigned mtu = 8;             // frame layer
  bit crc_on = 1'b1;                // frame layer
  link_sequencer sqr;
  // Function: new
  //
  // Constructs `big_traffic_seq`.
  function new(string name = "big_traffic_seq"); super.new(name); endfunction
  task body();
    bit [7:0] pay[$]; bit [7:0] pkt[$]; bit [7:0] crc; link_item it; int unsigned n;
    // SMELL, concern 1 of 3: build the packet, its payload and its header together.
    for (int i = 0; i < n_words * 4; i++) pay.push_back(i[7:0]);
    // HEADER 1 of 3: the header bytes themselves.
    pkt.push_back(8'hAA); pkt.push_back(etype[15:8]); pkt.push_back(etype[7:0]);
    foreach (pay[i]) pkt.push_back(pay[i]);
    // SMELL, concern 2 of 3: fragment into frames and add a CRC.
    // HEADER 2 of 3: the literal 3 is the length of the header pushed above.
    n = (pay.size() + 3 + mtu - 1) / mtu;
    for (int f = 0; f < n; f++) begin
      crc = 8'h00;
      // SMELL, concern 3 of 3: build and push the link bytes.
      for (int i = 0; i < mtu && pkt.size() > 0; i++) begin
        it = link_item::type_id::create("it");
        // HEADER 3 of 3: sop marks the header bytes, so this 3 is the header length again.
        it.data = pkt.pop_front(); it.sop = (f == 0 && i < 3); crc ^= it.data;
        sqr.put(it);
      end
      if (crc_on) begin it = link_item::type_id::create("it"); it.data = crc; sqr.put(it); end
    end
  endtask
endclass
//----------------------------------------------------------------------------
// Class: eth_test
//
// Anti-pattern baseline class `eth_test` for Layered Sequencer (seq-layered-sequencer).
//----------------------------------------------------------------------------
class eth_test extends uvm_test;
  `uvm_component_utils(eth_test)
  link_sequencer sqr;
  // Function: new
  //
  // Constructs `eth_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    sqr = link_sequencer::type_id::create("sqr", this);
  endfunction
  // Task: run_phase
  //
  // SMELL: the test sets three of the four knobs, reaching into both protocol layers.
  task run_phase(uvm_phase phase);
    big_traffic_seq s = big_traffic_seq::type_id::create("s");
    s.sqr = sqr; s.n_words = 8; s.etype = 16'h86DD; s.mtu = 16; s.body();
  endtask
endclass
