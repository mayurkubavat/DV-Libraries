//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Config Object per Agent (cfg-config-object) — AFTER example.
// One typed configuration object per agent; the agent fetches it once and
// injects the handle into its children with zero wildcard lookups.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: cfg_config_object_pkg
//
// Single typed config-object-per-agent pattern example.
//------------------------------------------------------------------------------
package cfg_config_object_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: bus_agent_cfg
  //
  // Typed configuration object aggregating all knobs for <bus_agent>.
  //----------------------------------------------------------------------------
  class bus_agent_cfg extends uvm_object;
    `uvm_object_utils(bus_agent_cfg)

    uvm_active_passive_enum is_active       = UVM_ACTIVE;
    int unsigned            max_outstanding = 32'd8;
    bit                     pipelined       = 1'b1;
    int unsigned            idle_cycles     = 32'd2;
    bit                     check_protocol  = 1'b1;

    // Function: new
    //
    // Constructs `bus_agent_cfg` with safe default knobs.
    function new(string name = "bus_agent_cfg");
      super.new(name);
    endfunction : new
  endclass : bus_agent_cfg

  //----------------------------------------------------------------------------
  // Class: bus_driver
  //
  // Driver receiving its <bus_agent_cfg> handle directly from <bus_agent>.
  //----------------------------------------------------------------------------
  class bus_driver extends uvm_driver;
    `uvm_component_utils(bus_driver)

    bus_agent_cfg cfg = null;

    // Function: new
    //
    // Constructs `bus_driver` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Verifies `cfg` was injected before build completes.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (cfg == null) begin
        `uvm_fatal("WIRE", {get_full_name(), ": cfg not injected"})
      end
    endfunction : build_phase
  endclass : bus_driver

  //----------------------------------------------------------------------------
  // Class: bus_monitor
  //
  // Monitor receiving its <bus_agent_cfg> handle directly from <bus_agent>.
  //----------------------------------------------------------------------------
  class bus_monitor extends uvm_monitor;
    `uvm_component_utils(bus_monitor)

    bus_agent_cfg cfg = null;

    // Function: new
    //
    // Constructs `bus_monitor` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Verifies `cfg` was injected before build completes.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (cfg == null) begin
        `uvm_fatal("WIRE", {get_full_name(), ": cfg not injected"})
      end
    endfunction : build_phase
  endclass : bus_monitor

  //----------------------------------------------------------------------------
  // Class: bus_agent
  //
  // Agent performing one `uvm_config_db` fetch and wiring `cfg` to children.
  //----------------------------------------------------------------------------
  class bus_agent extends uvm_agent;
    `uvm_component_utils(bus_agent)

    bus_agent_cfg cfg = null;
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
    // Fetches `cfg` once, always creates `mon`, and creates `drv` when active.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(bus_agent_cfg)::get(this, "", "cfg", cfg)) begin
        `uvm_fatal("CFG", {"no bus_agent_cfg for ", get_full_name()})
      end
      is_active = cfg.is_active;
      mon       = bus_monitor::type_id::create("mon", this);
      mon.cfg   = cfg;
      if (get_is_active() == UVM_ACTIVE) begin
        drv     = bus_driver::type_id::create("drv", this);
        drv.cfg = cfg;
      end
    endfunction : build_phase
  endclass : bus_agent

  //----------------------------------------------------------------------------
  // Class: bus_env
  //
  // Environment constructing `agt_cfg`, overriding one field, and publishing it
  // to `agt` with an exact instance path.
  //----------------------------------------------------------------------------
  class bus_env extends uvm_env;
    `uvm_component_utils(bus_env)

    bus_agent     agt;
    bus_agent_cfg agt_cfg;

    // Function: new
    //
    // Constructs `bus_env` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Creates `agt_cfg`, publishes it to `agt`, and builds `agt`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      agt_cfg                 = bus_agent_cfg::type_id::create("agt_cfg");
      agt_cfg.max_outstanding = 32'd16;
      uvm_config_db#(bus_agent_cfg)::set(this, "agt", "cfg", agt_cfg);
      agt = bus_agent::type_id::create("agt", this);
    endfunction : build_phase
  endclass : bus_env
endpackage : cfg_config_object_pkg
