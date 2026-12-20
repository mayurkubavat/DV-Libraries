//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Passive Monitor (agt-passive-monitor) — AFTER example.
// The monitor only samples and publishes on `ap`; <i2c_responder> subscribes
// and owns every pin write, enabling passive SoC reuse on the same interface.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Interface: i2c_if
//
// Plain-signal I2C bus interface (no clocking blocks, no modports).
//------------------------------------------------------------------------------
interface i2c_if (
  input logic scl
);
  timeunit 1ns;
  timeprecision 1ps;

  logic sda;
  logic ack_n;
endinterface : i2c_if

//------------------------------------------------------------------------------
// Package: agt_passive_monitor_pkg
//
// Passive monitor and separate responder agent pattern example.
//------------------------------------------------------------------------------
package agt_passive_monitor_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: i2c_item
  //
  // I2C address-phase transaction carrying 7-bit `addr` and R/W bit `is_write`.
  //----------------------------------------------------------------------------
  class i2c_item extends uvm_sequence_item;
    `uvm_object_utils(i2c_item)

    bit [6:0] addr     = 7'h00;
    bit       is_write = 1'b0;

    // Function: new
    //
    // Constructs an `i2c_item`.
    function new(string name = "i2c_item");
      super.new(name);
    endfunction : new

    // Function: do_copy
    //
    // Copies `addr` and `is_write` from ~rhs~.
    virtual function void do_copy(uvm_object rhs);
      i2c_item rhs_t;
      super.do_copy(rhs);
      if ($cast(rhs_t, rhs)) begin
        addr     = rhs_t.addr;
        is_write = rhs_t.is_write;
      end
    endfunction : do_copy

    // Function: do_compare
    //
    // Compares `addr` and `is_write` against ~rhs~.
    virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
      i2c_item rhs_t;
      if (!$cast(rhs_t, rhs)) begin
        return 1'b0;
      end
      return super.do_compare(rhs, comparer) &&
             (addr == rhs_t.addr) && (is_write == rhs_t.is_write);
    endfunction : do_compare

    // Function: convert2string
    //
    // Formats `addr` and `is_write` for log messages.
    virtual function string convert2string();
      return $sformatf("addr=0x%02h is_write=%0b", addr, is_write);
    endfunction : convert2string
  endclass : i2c_item

  //----------------------------------------------------------------------------
  // Class: i2c_monitor
  //
  // Strictly passive I2C monitor sampling `vif` and broadcasting on `ap`.
  //----------------------------------------------------------------------------
  class i2c_monitor extends uvm_monitor;
    `uvm_component_utils(i2c_monitor)

    virtual i2c_if             vif;
    uvm_analysis_port#(i2c_item) ap;

    // Function: new
    //
    // Constructs `i2c_monitor` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Creates `ap` and retrieves `vif` from `uvm_config_db`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      ap = new("ap", this);
      if (!uvm_config_db#(virtual i2c_if)::get(this, "", "vif", vif)) begin
        `uvm_fatal("VIF", "no vif")
      end
    endfunction : build_phase

    // Task: run_phase
    //
    // Samples address and R/W bits from `vif` without driving any signal.
    virtual task run_phase(uvm_phase phase);
      i2c_item it;
      super.run_phase(phase);
      forever begin
        @(negedge vif.sda);
        it = i2c_item::type_id::create("it");
        for (int i = 6; i >= 0; i--) begin
          @(posedge vif.scl);
          it.addr[i] = vif.sda;
        end
        @(posedge vif.scl);
        it.is_write = vif.sda;
        ap.write(it);
      end
    endtask : run_phase
  endclass : i2c_monitor

  //----------------------------------------------------------------------------
  // Class: i2c_responder
  //
  // Active responder component subscribing to <i2c_monitor::ap> and owning all
  // pin writes (`ack_n` and `sda`).
  //----------------------------------------------------------------------------
  class i2c_responder extends uvm_driver#(i2c_item);
    `uvm_component_utils(i2c_responder)

    uvm_analysis_imp#(i2c_item, i2c_responder) imp;
    virtual i2c_if                             vif;

    protected bit [6:0] m_addr      = 7'h2A;
    protected bit [7:0] m_rsp_data  = 8'hA5;
    protected bit       m_addressed = 1'b0;

    // Function: new
    //
    // Constructs `i2c_responder` and its analysis imp `imp`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
      imp = new("imp", this);
    endfunction : new

    // Function: build_phase
    //
    // Retrieves `vif` from `uvm_config_db`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual i2c_if)::get(this, "", "vif", vif)) begin
        `uvm_fatal("VIF", "no vif")
      end
    endfunction : build_phase

    // Function: write
    //
    // Latches `m_addressed` when an observed address matches `m_addr`.
    virtual function void write(i2c_item it);
      if (it.addr == m_addr) begin
        m_addressed = 1'b1;
      end
    endfunction : write

    // Task: run_phase
    //
    // Drives ACK and response byte on `negedge vif.scl` when addressed.
    virtual task run_phase(uvm_phase phase);
      super.run_phase(phase);
      forever begin
        wait (m_addressed == 1'b1);
        @(negedge vif.scl);
        vif.ack_n <= 1'b0;
        @(negedge vif.scl);
        vif.ack_n <= 1'b1;
        for (int i = 7; i >= 0; i--) begin
          @(negedge vif.scl);
          vif.sda <= m_rsp_data[i];
        end
        m_addressed = 1'b0;
      end
    endtask : run_phase
  endclass : i2c_responder

  //----------------------------------------------------------------------------
  // Class: i2c_agent
  //
  // Agent always building `mon` and building `rsp` only when `UVM_ACTIVE`.
  //----------------------------------------------------------------------------
  class i2c_agent extends uvm_agent;
    `uvm_component_utils(i2c_agent)

    i2c_monitor   mon;
    i2c_responder rsp;

    // Function: new
    //
    // Constructs `i2c_agent` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Builds `mon` unconditionally and `rsp` only in `UVM_ACTIVE` mode.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      mon = i2c_monitor::type_id::create("mon", this);
      if (get_is_active() == UVM_ACTIVE) begin
        rsp = i2c_responder::type_id::create("rsp", this);
      end
    endfunction : build_phase

    // Function: connect_phase
    //
    // Connects `mon.ap` to `rsp.imp` when operating in `UVM_ACTIVE` mode.
    virtual function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      if (get_is_active() == UVM_ACTIVE) begin
        mon.ap.connect(rsp.imp);
      end
    endfunction : connect_phase
  endclass : i2c_agent

  //----------------------------------------------------------------------------
  // Class: i2c_env
  //
  // Environment hosting one active block agent and one passive SoC observer
  // on the same interface without pin contention.
  //----------------------------------------------------------------------------
  class i2c_env extends uvm_env;
    `uvm_component_utils(i2c_env)

    i2c_agent blk_agt;
    i2c_agent soc_agt;

    // Function: new
    //
    // Constructs `i2c_env` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Instantiates active `blk_agt` and passive `soc_agt`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      blk_agt           = i2c_agent::type_id::create("blk_agt", this);
      soc_agt           = i2c_agent::type_id::create("soc_agt", this);
      soc_agt.is_active = UVM_PASSIVE;
    endfunction : build_phase
  endclass : i2c_env
endpackage : agt_passive_monitor_pkg
