//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Interface-Class Role Contract (fnd-interface-class-role) — AFTER example.
// One SV-2012 `interface class` per orthogonal capability; each component
// extends its UVM base and implements only the roles it genuinely plays.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: fnd_interface_class_role_pkg
//
// Orthogonal role contracts using SystemVerilog `interface class`.
//------------------------------------------------------------------------------
package fnd_interface_class_role_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: resettable
  //
  // Role contract for components supporting mid-simulation reset callbacks.
  //----------------------------------------------------------------------------
  interface class resettable;
    // Function: on_reset
    //
    // Clears transient component state on reset assertion.
    pure virtual function void on_reset();
  endclass : resettable

  //----------------------------------------------------------------------------
  // Class: dumpable
  //
  // Role contract for components providing a one-line diagnostic summary.
  //----------------------------------------------------------------------------
  interface class dumpable;
    // Function: dump
    //
    // Returns a formatted diagnostic status string.
    pure virtual function string dump();
  endclass : dumpable

  //----------------------------------------------------------------------------
  // Class: clockable
  //
  // Role contract for components stepped once per cycle.
  //----------------------------------------------------------------------------
  interface class clockable;
    // Function: tick
    //
    // Advances component cycle bookkeeping by one cycle.
    pure virtual function void tick();
  endclass : clockable

  //----------------------------------------------------------------------------
  // Class: tb_registry
  //
  // Role-indexed registry dispatching reset, tick, and dump calls only to
  // components implementing the matching `interface class`.
  //----------------------------------------------------------------------------
  class tb_registry extends uvm_component;
    `uvm_component_utils(tb_registry)

    resettable r_q[$];
    dumpable   d_q[$];
    clockable  c_q[$];

    // Function: new
    //
    // Constructs `tb_registry` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: reset_all
    //
    // Invokes <resettable::on_reset> on all registered resettable components.
    virtual function void reset_all();
      foreach (r_q[i]) begin
        r_q[i].on_reset();
      end
    endfunction : reset_all

    // Function: tick_all
    //
    // Invokes <clockable::tick> on all registered clockable components.
    virtual function void tick_all();
      foreach (c_q[i]) begin
        c_q[i].tick();
      end
    endfunction : tick_all

    // Function: dump_all
    //
    // Logs <dumpable::dump> output for all registered dumpable components.
    virtual function void dump_all();
      foreach (d_q[i]) begin
        `uvm_info("DUMP", d_q[i].dump(), UVM_LOW)
      end
    endfunction : dump_all
  endclass : tb_registry

  //----------------------------------------------------------------------------
  // Class: pkt_driver
  //
  // Packet driver implementing the <resettable> and <clockable> roles.
  //----------------------------------------------------------------------------
  class pkt_driver extends uvm_driver#(uvm_sequence_item) implements resettable, clockable;
    `uvm_component_utils(pkt_driver)

    tb_registry  reg_h  = null;
    int unsigned cycles = 32'd0;

    // Function: new
    //
    // Constructs `pkt_driver` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Registers `this` into the resettable and clockable queues of `reg_h`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (reg_h == null) begin
        `uvm_fatal("WIRE", {get_full_name(), ": no registry injected"})
      end
      reg_h.r_q.push_back(this);
      reg_h.c_q.push_back(this);
    endfunction : build_phase

    // Function: on_reset
    //
    // Resets the driver cycle counter to zero.
    virtual function void on_reset();
      cycles = 32'd0;
    endfunction : on_reset

    // Function: tick
    //
    // Increments the driver cycle counter.
    virtual function void tick();
      cycles++;
    endfunction : tick
  endclass : pkt_driver

  //----------------------------------------------------------------------------
  // Class: pkt_monitor
  //
  // Packet monitor implementing the <resettable> and <dumpable> roles.
  //----------------------------------------------------------------------------
  class pkt_monitor extends uvm_monitor implements resettable, dumpable;
    `uvm_component_utils(pkt_monitor)

    tb_registry  reg_h = null;
    int unsigned seen  = 32'd0;

    // Function: new
    //
    // Constructs `pkt_monitor` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Registers `this` into the resettable and dumpable queues of `reg_h`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (reg_h == null) begin
        `uvm_fatal("WIRE", {get_full_name(), ": no registry injected"})
      end
      reg_h.r_q.push_back(this);
      reg_h.d_q.push_back(this);
    endfunction : build_phase

    // Function: on_reset
    //
    // Resets the observed packet counter to zero.
    virtual function void on_reset();
      seen = 32'd0;
    endfunction : on_reset

    // Function: dump
    //
    // Returns the observed packet count summary.
    virtual function string dump();
      return $sformatf("seen=%0d", seen);
    endfunction : dump
  endclass : pkt_monitor

  //----------------------------------------------------------------------------
  // Class: pkt_scoreboard
  //
  // Packet scoreboard implementing only the <dumpable> role.
  //----------------------------------------------------------------------------
  class pkt_scoreboard extends uvm_component implements dumpable;
    `uvm_component_utils(pkt_scoreboard)

    tb_registry  reg_h      = null;
    int unsigned mismatches = 32'd0;

    // Function: new
    //
    // Constructs `pkt_scoreboard` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: compare
    //
    // Records a comparison mismatch and reports an error when ~ok~ is `0`.
    virtual function void compare(bit ok);
      if (!ok) begin
        mismatches++;
        `uvm_error("PKT_SB", "packet comparison mismatch")
      end
    endfunction : compare

    // Function: build_phase
    //
    // Registers `this` into the dumpable queue of `reg_h`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (reg_h == null) begin
        `uvm_fatal("WIRE", {get_full_name(), ": no registry injected"})
      end
      reg_h.d_q.push_back(this);
    endfunction : build_phase

    // Function: dump
    //
    // Returns the mismatch counter summary.
    virtual function string dump();
      return $sformatf("mismatches=%0d", mismatches);
    endfunction : dump
  endclass : pkt_scoreboard

  //----------------------------------------------------------------------------
  // Class: pkt_env
  //
  // Environment creating `reg_h` and injecting it into driver, monitor, and
  // scoreboard components.
  //----------------------------------------------------------------------------
  class pkt_env extends uvm_env;
    `uvm_component_utils(pkt_env)

    tb_registry    reg_h;
    pkt_driver     drv;
    pkt_monitor    mon;
    pkt_scoreboard sb;

    // Function: new
    //
    // Constructs `pkt_env` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Instantiates child components and injects `reg_h` explicitly.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      reg_h     = tb_registry::type_id::create("reg_h", this);
      drv       = pkt_driver::type_id::create("drv", this);
      mon       = pkt_monitor::type_id::create("mon", this);
      sb        = pkt_scoreboard::type_id::create("sb", this);
      drv.reg_h = reg_h;
      mon.reg_h = reg_h;
      sb.reg_h  = reg_h;
    endfunction : build_phase
  endclass : pkt_env
endpackage : fnd_interface_class_role_pkg
