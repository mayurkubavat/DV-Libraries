//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Explicit Dependency Wiring (cfg-explicit-wiring) — Recommended AFTER implementation demonstrating UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: the env assembles its children and injects what each needs by handle.
// config_db appears once, at the test-to-env boundary. Dependencies are visible
// as typed members, and a missing one fails at the single place it is wired.
class link_cfg extends uvm_object;
  `uvm_object_utils(link_cfg)
  int unsigned lanes = 4;
  // Function: new
  //
  // Constructs `link_cfg`.
  function new(string name = "link_cfg"); super.new(name); endfunction : new
endclass : link_cfg
//----------------------------------------------------------------------------
// Class: lane_driver
//
// Explicit Dependency Wiring (cfg-explicit-wiring) reference class `lane_driver`.
//----------------------------------------------------------------------------
class lane_driver extends uvm_driver;
  `uvm_component_utils(lane_driver)
  link_cfg cfg;                       // injected by the agent, never looked up
  // Function: new
  //
  // Constructs `lane_driver`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (cfg == null) `uvm_fatal("WIRE", {get_full_name(), ": cfg not injected"})
  endfunction
endclass : lane_driver
//----------------------------------------------------------------------------
// Class: lane_agent
//
// Explicit Dependency Wiring (cfg-explicit-wiring) reference class `lane_agent`.
//----------------------------------------------------------------------------
class lane_agent extends uvm_agent;
  `uvm_component_utils(lane_agent)
  link_cfg cfg; lane_driver drv;
  // Function: new
  //
  // Constructs `lane_agent`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (cfg == null) `uvm_fatal("WIRE", {get_full_name(), ": cfg not injected"})
    drv = lane_driver::type_id::create("drv", this);
    drv.cfg = cfg;
  endfunction
endclass : lane_agent
//----------------------------------------------------------------------------
// Class: link_env
//
// Explicit Dependency Wiring (cfg-explicit-wiring) reference class `link_env`.
//----------------------------------------------------------------------------
class link_env extends uvm_env;
  `uvm_component_utils(link_env)
  link_cfg cfg; lane_agent lanes[];
  // Function: new
  //
  // Constructs `link_env`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(link_cfg)::get(this, "", "cfg", cfg))   // the one boundary lookup
      `uvm_fatal("CFG", "link_env needs a link_cfg from the test")
    lanes = new[cfg.lanes];
    foreach (lanes[i]) begin
      lanes[i] = lane_agent::type_id::create($sformatf("lane%0d", i), this);
      lanes[i].cfg = cfg;                                        // assembler wiring
    end
  endfunction
endclass : link_env
//----------------------------------------------------------------------------
// Class: link_test
//
// Explicit Dependency Wiring (cfg-explicit-wiring) reference class `link_test`.
//----------------------------------------------------------------------------
class link_test extends uvm_test;
  `uvm_component_utils(link_test)
  link_env env; link_cfg cfg;
  // Function: new
  //
  // Constructs `link_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    cfg = link_cfg::type_id::create("cfg");
    uvm_config_db#(link_cfg)::set(this, "env", "cfg", cfg);     // exact scope, one set
    env = link_env::type_id::create("env", this);
  endfunction
endclass : link_test
