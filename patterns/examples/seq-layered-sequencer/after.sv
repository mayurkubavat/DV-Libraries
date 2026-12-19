`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: one sequence per protocol layer, with a translation component between them. pkt_seq makes
// pkt_items on psqr, pkt_to_frame_layer runs a frame_seq over each one's bytes, and the frames
// land on fsqr. Each layer owns its own knobs and format. See README for the byte layer.
class pkt_item extends uvm_sequence_item;
  `uvm_object_utils(pkt_item)
  bit [15:0] etype = 16'h0000; bit [7:0] payload[$];   // zeroed for lint; pkt_seq sets etype
  function new(string name = "pkt_item"); super.new(name); endfunction
  // KEY MOVE: the packet header format is written once, here, and read nowhere else.
  function void serialize(ref bit [7:0] b[$]);
    b.delete(); b.push_back(8'hAA); b.push_back(etype[15:8]); b.push_back(etype[7:0]);
    foreach (payload[i]) b.push_back(payload[i]);
  endfunction
endclass
class frame_item extends uvm_sequence_item;
  `uvm_object_utils(frame_item)
  bit [7:0] fbody[$]; bit [7:0] crc;
  function new(string name = "frame_item"); super.new(name); endfunction
endclass
class q_sequencer #(type T = uvm_sequence_item) extends uvm_sequencer#(T);
  `uvm_component_param_utils(q_sequencer#(T))
  T q[$];   // the stub has no pull port, so put and get stand in for one. See README.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  task put(T it); q.push_back(it); endtask
  task get(output T it); wait (q.size() > 0); it = q.pop_front(); endtask
endclass
typedef q_sequencer#(pkt_item) pkt_sequencer; typedef q_sequencer#(frame_item) frame_sequencer;
class pkt_seq extends uvm_sequence#(pkt_item);
  `uvm_object_utils(pkt_seq)
  // KEY MOVE: both packet-layer knobs live here, and no other layer's knob does.
  int unsigned n_words = 4; bit [15:0] etype = 16'h0800; pkt_sequencer sqr;
  function new(string name = "pkt_seq"); super.new(name); endfunction
  task body();
    pkt_item p = pkt_item::type_id::create("p"); p.etype = etype;
    for (int i = 0; i < n_words * 4; i++) p.payload.push_back(i[7:0]);
    sqr.put(p);
  endtask
endclass
class frame_seq extends uvm_sequence#(frame_item);
  `uvm_object_utils(frame_seq)
  // KEY MOVE: fragmentation and both knobs of the frame layer live here and nowhere else.
  int unsigned mtu = 8; bit crc_on = 1'b1; bit [7:0] src[$]; frame_sequencer sqr;
  function new(string name = "frame_seq"); super.new(name); endfunction
  task body();
    frame_item f;  while (src.size() > 0) begin f = frame_item::type_id::create("f");
      while (f.fbody.size() < mtu && src.size() > 0) begin if (crc_on) f.crc ^= src[0];
        f.fbody.push_back(src.pop_front()); end
      sqr.put(f); end
  endtask
endclass
// KEY MOVE: the translation between two layers is a component, not a step inside a sequence.
class pkt_to_frame_layer extends uvm_component;
  `uvm_component_utils(pkt_to_frame_layer)
  pkt_sequencer up; frame_sequencer down;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase); super.build_phase(phase);
    if (up == null || down == null) `uvm_fatal("SQR", "layer was given no sequencer pair")
  endfunction
  task run_phase(uvm_phase phase);
    pkt_item p; bit [7:0] b[$]; frame_seq fs;
    forever begin up.get(p); p.serialize(b); fs = frame_seq::type_id::create("fs");
      fs.src = b; fs.sqr = down; fs.body(); end
  endtask
endclass
class eth_test extends uvm_test;
  `uvm_component_utils(eth_test)
  pkt_sequencer psqr; frame_sequencer fsqr; pkt_to_frame_layer lyr;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase); super.build_phase(phase);
    psqr = pkt_sequencer::type_id::create("psqr", this);
    fsqr = frame_sequencer::type_id::create("fsqr", this);
    lyr = pkt_to_frame_layer::type_id::create("lyr", this); lyr.up = psqr; lyr.down = fsqr;
  endfunction
  // KEY MOVE: the test starts one sequence, at the top layer, and sets only that layer's knobs.
  task run_phase(uvm_phase phase);
    pkt_seq s = pkt_seq::type_id::create("s"); s.sqr = psqr; s.n_words = 8; s.body();
  endtask
endclass
