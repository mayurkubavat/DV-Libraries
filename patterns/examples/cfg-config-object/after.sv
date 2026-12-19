//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Config Object per Agent (cfg-config-object) — Recommended AFTER implementation demonstrating UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: one config object per agent; the agent fetches it once and hands the
// handle to its children. No wildcards, one lookup per agent.
class bus_agent_cfg extends uvm_object;
  `uvm_object_utils(bus_agent_cfg)
  uvm_active_passive_enum is_active = UVM_ACTIVE;
  int unsigned max_outstanding = 8;
  bit          pipelined       = 1;
  int unsigned idle_cycles     = 2;
  bit          check_protocol  = 1;
  // Function: new
  //
  // Constructs `bus_agent_cfg`.
  function new(string name = "bus_agent_cfg"); super.new(name); endfunction : new
endclass : bus_agent_cfg
//----------------------------------------------------------------------------
// Class: bus_driver
//
// Config Object per Agent (cfg-config-object) reference class `bus_driver`.
//----------------------------------------------------------------------------
class bus_driver extends uvm_driver;
  `uvm_component_utils(bus_driver)
  bus_agent_cfg cfg;                  // injected by the agent, never looked up
  // Function: new
  //
  // Constructs `bus_driver`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (cfg == null) `uvm_fatal("WIRE", {get_full_name(), ": cfg not injected"})
  endfunction
endclass : bus_driver
//----------------------------------------------------------------------------
// Class: bus_monitor
//
// Config Object per Agent (cfg-config-object) reference class `bus_monitor`.
//----------------------------------------------------------------------------
class bus_monitor extends uvm_monitor;
  `uvm_component_utils(bus_monitor)
  bus_agent_cfg cfg;                  // injected by the agent, never looked up
  // Function: new
  //
  // Constructs `bus_monitor`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (cfg == null) `uvm_fatal("WIRE", {get_full_name(), ": cfg not injected"})
  endfunction
endclass : bus_monitor
//----------------------------------------------------------------------------
// Class: bus_agent
//
// Config Object per Agent (cfg-config-object) reference class `bus_agent`.
//----------------------------------------------------------------------------
class bus_agent extends uvm_agent;
  `uvm_component_utils(bus_agent)
  bus_agent_cfg cfg; bus_driver drv; bus_monitor mon;
  // Function: new
  //
  // Constructs `bus_agent`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(bus_agent_cfg)::get(this, "", "cfg", cfg))
      `uvm_fatal("CFG", {"no bus_agent_cfg for ", get_full_name()})
    mon = bus_monitor::type_id::create("mon", this);
    mon.cfg = cfg;
    if (cfg.is_active == UVM_ACTIVE) begin
      drv = bus_driver::type_id::create("drv", this);
      drv.cfg = cfg;
    end
  endfunction
endclass : bus_agent
//----------------------------------------------------------------------------
// Class: bus_env
//
// Config Object per Agent (cfg-config-object) reference class `bus_env`.
//----------------------------------------------------------------------------
class bus_env extends uvm_env;
  `uvm_component_utils(bus_env)
  bus_agent agt; bus_agent_cfg agt_cfg;
  // Function: new
  //
  // Constructs `bus_env`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    agt_cfg = bus_agent_cfg::type_id::create("agt_cfg");
    agt_cfg.max_outstanding = 16;  // the one override; the rest keep their defaults
    uvm_config_db#(bus_agent_cfg)::set(this, "agt", "cfg", agt_cfg);
    agt = bus_agent::type_id::create("agt", this);
  endfunction
endclass : bus_env
