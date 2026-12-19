//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Virtual Sequence Coordinator (seq-virtual-coordinator) — AFTER example.
// <dma_vseq> owns cross-agent ordering via injected sequencer handles,
// <sys_env> wires them in `connect_phase`, and <dma_test> starts one virtual
// sequence without reaching into sibling drivers or monitors.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: seq_virtual_coordinator_pkg
//
// Multi-agent coordination via a virtual sequence with injected sequencers.
//------------------------------------------------------------------------------
package seq_virtual_coordinator_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: bus_item
  //
  // Bus transaction carrying 32-bit `addr` and `data`.
  //----------------------------------------------------------------------------
  class bus_item extends uvm_sequence_item;
    `uvm_object_utils(bus_item)

    bit [31:0] addr = 32'h0;
    bit [31:0] data = 32'h0;

    // Function: new
    //
    // Constructs a `bus_item`.
    function new(string name = "bus_item");
      super.new(name);
    endfunction : new

    // Function: do_copy
    //
    // Copies `addr` and `data` from ~rhs~.
    virtual function void do_copy(uvm_object rhs);
      bus_item rhs_t;
      super.do_copy(rhs);
      if ($cast(rhs_t, rhs)) begin
        addr = rhs_t.addr;
        data = rhs_t.data;
      end
    endfunction : do_copy

    // Function: do_compare
    //
    // Compares `addr` and `data` against ~rhs~.
    virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
      bus_item rhs_t;
      if (!$cast(rhs_t, rhs)) begin
        return 1'b0;
      end
      return super.do_compare(rhs, comparer) &&
             (addr == rhs_t.addr) && (data == rhs_t.data);
    endfunction : do_compare

    // Function: convert2string
    //
    // Formats `addr` and `data` for diagnostic logs.
    virtual function string convert2string();
      return $sformatf("addr=0x%08h data=0x%08h", addr, data);
    endfunction : convert2string
  endclass : bus_item

  //----------------------------------------------------------------------------
  // Class: bus_sequencer
  //
  // Queue-backed bus sequencer exposing `put` for the minimal UVM stub.
  //----------------------------------------------------------------------------
  class bus_sequencer extends uvm_sequencer#(bus_item);
    `uvm_component_utils(bus_sequencer)

    protected bus_item m_q[$];

    // Function: new
    //
    // Constructs `bus_sequencer` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Task: put
    //
    // Enqueues ~it~ onto `m_q`.
    virtual task put(bus_item it);
      m_q.push_back(it);
    endtask : put
  endclass : bus_sequencer

  //----------------------------------------------------------------------------
  // Class: bus_driver
  //
  // Bus driver owning its internal control shadow (`m_ctrl`).
  //----------------------------------------------------------------------------
  class bus_driver extends uvm_driver#(bus_item);
    `uvm_component_utils(bus_driver)

    protected bit [31:0] m_ctrl = 32'h0;

    // Function: new
    //
    // Constructs `bus_driver` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
  endclass : bus_driver

  //----------------------------------------------------------------------------
  // Class: bus_monitor
  //
  // Bus monitor holding `last_item` with zero external reach-through reads.
  //----------------------------------------------------------------------------
  class bus_monitor extends uvm_monitor;
    `uvm_component_utils(bus_monitor)

    bus_item last_item = null;

    // Function: new
    //
    // Constructs `bus_monitor` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
  endclass : bus_monitor

  //----------------------------------------------------------------------------
  // Class: bus_agent
  //
  // Bus agent always building `mon`, and building `sqr` + `drv` only when
  // `UVM_ACTIVE`.
  //----------------------------------------------------------------------------
  class bus_agent extends uvm_agent;
    `uvm_component_utils(bus_agent)

    bus_sequencer sqr;
    bus_driver    drv;
    bus_monitor   mon;

    // Function: new
    //
    // Constructs `bus_agent` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Builds `mon` unconditionally and `sqr`/`drv` when `UVM_ACTIVE`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      mon = bus_monitor::type_id::create("mon", this);
      if (get_is_active() == UVM_ACTIVE) begin
        sqr = bus_sequencer::type_id::create("sqr", this);
        drv = bus_driver::type_id::create("drv", this);
      end
    endfunction : build_phase
  endclass : bus_agent

  //----------------------------------------------------------------------------
  // Class: cpu_reg_write_seq
  //
  // Per-agent CPU register write sequence depending only on its own sequencer.
  //----------------------------------------------------------------------------
  class cpu_reg_write_seq extends uvm_sequence#(bus_item);
    `uvm_object_utils(cpu_reg_write_seq)

    bit [31:0]    data = 32'h1;
    bus_sequencer sqr  = null;

    // Function: new
    //
    // Constructs `cpu_reg_write_seq`.
    function new(string name = "cpu_reg_write_seq");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Issues a single register write item to `sqr`.
    virtual task body();
      bus_item it = bus_item::type_id::create("it");
      it.data = data;
      sqr.put(it);
    endtask : body
  endclass : cpu_reg_write_seq

  //----------------------------------------------------------------------------
  // Class: dma_transfer_seq
  //
  // Per-agent DMA burst sequence depending only on its own sequencer.
  //----------------------------------------------------------------------------
  class dma_transfer_seq extends uvm_sequence#(bus_item);
    `uvm_object_utils(dma_transfer_seq)

    int unsigned  n_beats = 32'd4;
    bus_sequencer sqr     = null;

    // Function: new
    //
    // Constructs `dma_transfer_seq`.
    function new(string name = "dma_transfer_seq");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Issues `n_beats` sequential DMA items to `sqr`.
    virtual task body();
      bus_item it;
      for (int unsigned i = 32'd0; i < n_beats; i++) begin
        it      = bus_item::type_id::create("it");
        it.addr = i;
        sqr.put(it);
      end
    endtask : body
  endclass : dma_transfer_seq

  //----------------------------------------------------------------------------
  // Class: dma_vseq
  //
  // Virtual sequence coordinator receiving `cpu_sqr` and `dma_sqr` handles and
  // sequencing the CPU setup before the DMA transfer.
  //----------------------------------------------------------------------------
  class dma_vseq extends uvm_sequence#(bus_item);
    `uvm_object_utils(dma_vseq)

    bus_sequencer cpu_sqr = null;
    bus_sequencer dma_sqr = null;

    // Function: new
    //
    // Constructs `dma_vseq`.
    function new(string name = "dma_vseq");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Runs CPU configuration write followed by DMA burst transfer.
    extern virtual task body();
  endclass : dma_vseq

  task dma_vseq::body();
    cpu_reg_write_seq w = cpu_reg_write_seq::type_id::create("w");
    dma_transfer_seq  x = dma_transfer_seq::type_id::create("x");
    if ((cpu_sqr == null) || (dma_sqr == null)) begin
      `uvm_fatal("SQR", "vseq has no sequencer pair")
    end
    w.sqr = cpu_sqr;
    w.body();
    x.sqr = dma_sqr;
    x.body();
  endtask : body

  //----------------------------------------------------------------------------
  // Class: sys_env
  //
  // System environment wiring `cpu_agt.sqr` and `dma_agt.sqr` into `vseq` in
  // `connect_phase`.
  //----------------------------------------------------------------------------
  class sys_env extends uvm_env;
    `uvm_component_utils(sys_env)

    bus_agent cpu_agt;
    bus_agent dma_agt;
    dma_vseq  vseq;

    // Function: new
    //
    // Constructs `sys_env` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Instantiates `cpu_agt`, `dma_agt`, and `vseq`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      cpu_agt = bus_agent::type_id::create("cpu_agt", this);
      dma_agt = bus_agent::type_id::create("dma_agt", this);
      vseq    = dma_vseq::type_id::create("vseq");
    endfunction : build_phase

    // Function: connect_phase
    //
    // Injects agent sequencer handles into `vseq`.
    virtual function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      vseq.cpu_sqr = cpu_agt.sqr;
      vseq.dma_sqr = dma_agt.sqr;
    endfunction : connect_phase
  endclass : sys_env

  //----------------------------------------------------------------------------
  // Class: dma_test
  //
  // Top-level test building `env` and launching the coordinated `env.vseq`.
  //----------------------------------------------------------------------------
  class dma_test extends uvm_test;
    `uvm_component_utils(dma_test)

    sys_env env;

    // Function: new
    //
    // Constructs `dma_test` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Constructs `env`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      env = sys_env::type_id::create("env", this);
    endfunction : build_phase

    // Task: run_phase
    //
    // Executes `env.vseq.body()`.
    virtual task run_phase(uvm_phase phase);
      super.run_phase(phase);
      env.vseq.body();
    endtask : run_phase
  endclass : dma_test
endpackage : seq_virtual_coordinator_pkg
