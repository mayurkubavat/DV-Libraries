//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Layered Sequencer (seq-layered-sequencer) — AFTER example.
// One sequence per protocol layer with a dedicated translation component
// (<pkt_to_frame_layer>) bridging upper packet items onto lower frame items.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: seq_layered_sequencer_pkg
//
// Layered protocol sequencer and translation component pattern example.
//------------------------------------------------------------------------------
package seq_layered_sequencer_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: pkt_item
  //
  // Upper-layer packet transaction owning the single canonical packet header
  // serialization format.
  //----------------------------------------------------------------------------
  class pkt_item extends uvm_sequence_item;
    `uvm_object_utils(pkt_item)

    bit [15:0] etype = 16'h0000;
    bit [7:0]  payload[$];

    // Function: new
    //
    // Constructs a `pkt_item`.
    function new(string name = "pkt_item");
      super.new(name);
    endfunction : new

    // Function: serialize
    //
    // Serializes header (`0xAA`, `etype`) and `payload` bytes into ~b~.
    virtual function void serialize(ref bit [7:0] b[$]);
      b.delete();
      b.push_back(8'hAA);
      b.push_back(etype[15:8]);
      b.push_back(etype[7:0]);
      foreach (payload[i]) begin
        b.push_back(payload[i]);
      end
    endfunction : serialize

    // Function: do_copy
    //
    // Copies `etype` and `payload` from ~rhs~.
    virtual function void do_copy(uvm_object rhs);
      pkt_item rhs_t;
      super.do_copy(rhs);
      if ($cast(rhs_t, rhs)) begin
        etype   = rhs_t.etype;
        payload = rhs_t.payload;
      end
    endfunction : do_copy

    // Function: do_compare
    //
    // Compares `etype` and `payload` against ~rhs~.
    virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
      pkt_item rhs_t;
      if (!$cast(rhs_t, rhs)) begin
        return 1'b0;
      end
      return super.do_compare(rhs, comparer) &&
             (etype == rhs_t.etype) && (payload == rhs_t.payload);
    endfunction : do_compare

    // Function: convert2string
    //
    // Formats `etype` and payload byte count for log output.
    virtual function string convert2string();
      return $sformatf("etype=0x%04h bytes=%0d", etype, payload.size());
    endfunction : convert2string
  endclass : pkt_item

  //----------------------------------------------------------------------------
  // Class: frame_item
  //
  // Lower-layer frame transaction carrying MTU-bounded bytes and XOR CRC.
  //----------------------------------------------------------------------------
  class frame_item extends uvm_sequence_item;
    `uvm_object_utils(frame_item)

    bit [7:0] fbody[$];
    bit [7:0] crc = 8'h00;

    // Function: new
    //
    // Constructs a `frame_item`.
    function new(string name = "frame_item");
      super.new(name);
    endfunction : new

    // Function: do_copy
    //
    // Copies `fbody` and `crc` from ~rhs~.
    virtual function void do_copy(uvm_object rhs);
      frame_item rhs_t;
      super.do_copy(rhs);
      if ($cast(rhs_t, rhs)) begin
        fbody = rhs_t.fbody;
        crc   = rhs_t.crc;
      end
    endfunction : do_copy

    // Function: do_compare
    //
    // Compares `fbody` and `crc` against ~rhs~.
    virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
      frame_item rhs_t;
      if (!$cast(rhs_t, rhs)) begin
        return 1'b0;
      end
      return super.do_compare(rhs, comparer) &&
             (fbody == rhs_t.fbody) && (crc == rhs_t.crc);
    endfunction : do_compare

    // Function: convert2string
    //
    // Formats frame length and `crc` for logging.
    virtual function string convert2string();
      return $sformatf("len=%0d crc=0x%02h", fbody.size(), crc);
    endfunction : convert2string
  endclass : frame_item

  //----------------------------------------------------------------------------
  // Class: q_sequencer
  //
  // Queue-backed stub sequencer exposing `put` and `get` for layered testing.
  //----------------------------------------------------------------------------
  class q_sequencer #(type T = uvm_sequence_item) extends uvm_sequencer#(T);
    `uvm_component_param_utils(q_sequencer#(T))

    protected T m_q[$];

    // Function: new
    //
    // Constructs `q_sequencer` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Task: put
    //
    // Enqueues transaction ~it~ into `m_q`.
    virtual task put(T it);
      m_q.push_back(it);
    endtask : put

    // Task: get
    //
    // Blocks until `m_q` is non-empty and dequeues the front item into ~it~.
    virtual task get(output T it);
      wait (m_q.size() > 32'd0);
      it = m_q.pop_front();
    endtask : get
  endclass : q_sequencer

  typedef q_sequencer#(pkt_item)   pkt_sequencer_t;
  typedef q_sequencer#(frame_item) frame_sequencer_t;

  //----------------------------------------------------------------------------
  // Class: pkt_seq
  //
  // Upper-layer packet sequence owning only packet-layer knobs (`n_words`,
  // `etype`).
  //----------------------------------------------------------------------------
  class pkt_seq extends uvm_sequence#(pkt_item);
    `uvm_object_utils(pkt_seq)

    localparam int unsigned BYTES_PER_WORD = 32'd4;

    int unsigned    n_words = 32'd4;
    bit [15:0]      etype   = 16'h0800;
    pkt_sequencer_t sqr     = null;

    // Function: new
    //
    // Constructs `pkt_seq`.
    function new(string name = "pkt_seq");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Builds one <pkt_item> and submits it to `sqr`.
    virtual task body();
      pkt_item p = pkt_item::type_id::create("p");
      p.etype = etype;
      for (int unsigned i = 32'd0; i < (n_words * BYTES_PER_WORD); i++) begin
        p.payload.push_back(i[7:0]);
      end
      sqr.put(p);
    endtask : body
  endclass : pkt_seq

  //----------------------------------------------------------------------------
  // Class: frame_seq
  //
  // Lower-layer framing sequence owning only MTU fragmentation and CRC knobs.
  //----------------------------------------------------------------------------
  class frame_seq extends uvm_sequence#(frame_item);
    `uvm_object_utils(frame_seq)

    int unsigned      mtu    = 32'd8;
    bit               crc_on = 1'b1;
    bit [7:0]         src[$];
    frame_sequencer_t sqr    = null;

    // Function: new
    //
    // Constructs `frame_seq`.
    function new(string name = "frame_seq");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Fragments `src` into MTU-sized <frame_item> objects on `sqr`.
    extern virtual task body();
  endclass : frame_seq

  task frame_seq::body();
    frame_item f;
    while (src.size() > 32'd0) begin
      f = frame_item::type_id::create("f");
      while ((f.fbody.size() < mtu) && (src.size() > 32'd0)) begin
        if (crc_on) begin
          f.crc ^= src[0];
        end
        f.fbody.push_back(src.pop_front());
      end
      sqr.put(f);
    end
  endtask : body

  //----------------------------------------------------------------------------
  // Class: pkt_to_frame_layer
  //
  // Translation component bridging upstream <pkt_item> traffic onto downstream
  // <frame_item> sequences.
  //----------------------------------------------------------------------------
  class pkt_to_frame_layer extends uvm_component;
    `uvm_component_utils(pkt_to_frame_layer)

    pkt_sequencer_t   up   = null;
    frame_sequencer_t down = null;

    // Function: new
    //
    // Constructs `pkt_to_frame_layer` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Verifies both `up` and `down` sequencers were wired.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if ((up == null) || (down == null)) begin
        `uvm_fatal("SQR", "layer was given no sequencer pair")
      end
    endfunction : build_phase

    // Task: run_phase
    //
    // Pulls each packet from `up`, serializes it, and runs <frame_seq> on `down`.
    extern virtual task run_phase(uvm_phase phase);
  endclass : pkt_to_frame_layer

  task pkt_to_frame_layer::run_phase(uvm_phase phase);
    pkt_item  p;
    bit [7:0] b[$];
    frame_seq fs;
    super.run_phase(phase);
    forever begin
      up.get(p);
      p.serialize(b);
      fs     = frame_seq::type_id::create("fs");
      fs.src = b;
      fs.sqr = down;
      fs.body();
    end
  endtask : run_phase

  //----------------------------------------------------------------------------
  // Class: eth_test
  //
  // Top-level test starting only the top-layer <pkt_seq> with packet-layer
  // knobs.
  //----------------------------------------------------------------------------
  class eth_test extends uvm_test;
    `uvm_component_utils(eth_test)

    pkt_sequencer_t    psqr;
    frame_sequencer_t  fsqr;
    pkt_to_frame_layer lyr;

    // Function: new
    //
    // Constructs `eth_test` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Instantiates upper/lower sequencers and wires `lyr`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      psqr     = pkt_sequencer_t::type_id::create("psqr", this);
      fsqr     = frame_sequencer_t::type_id::create("fsqr", this);
      lyr      = pkt_to_frame_layer::type_id::create("lyr", this);
      lyr.up   = psqr;
      lyr.down = fsqr;
    endfunction : build_phase

    // Task: run_phase
    //
    // Launches top-layer `pkt_seq` with `n_words = 8`.
    virtual task run_phase(uvm_phase phase);
      pkt_seq s = pkt_seq::type_id::create("s");
      super.run_phase(phase);
      s.sqr     = psqr;
      s.n_words = 32'd8;
      s.body();
    endtask : run_phase
  endclass : eth_test
endpackage : seq_layered_sequencer_pkg
