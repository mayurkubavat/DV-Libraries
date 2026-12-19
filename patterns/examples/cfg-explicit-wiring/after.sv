//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Explicit Dependency Wiring (cfg-explicit-wiring) — AFTER example.
// The environment assembles children and injects dependencies directly by
// handle; `uvm_config_db` appears only once at the test-to-env boundary.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: cfg_explicit_wiring_pkg
//
// Explicit hierarchical dependency injection pattern example.
//------------------------------------------------------------------------------
package cfg_explicit_wiring_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: link_cfg
  //
  // Link configuration object specifying active lane count.
  //----------------------------------------------------------------------------
  class link_cfg extends uvm_object;
    `uvm_object_utils(link_cfg)

    int unsigned lanes = 32'd4;

    // Function: new
    //
    // Constructs `link_cfg`.
    function new(string name = "link_cfg");
      super.new(name);
    endfunction : new
  endclass : link_cfg

  //----------------------------------------------------------------------------
  // Class: lane_driver
  //
  // Lane driver receiving `cfg` directly from <lane_agent>.
  //----------------------------------------------------------------------------
  class lane_driver extends uvm_driver;
    `uvm_component_utils(lane_driver)

    link_cfg cfg = null;

    // Function: new
    //
    // Constructs `lane_driver` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Verifies `cfg` was injected prior to build.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (cfg == null) begin
        `uvm_fatal("WIRE", {get_full_name(), ": cfg not injected"})
      end
    endfunction : build_phase
  endclass : lane_driver

  //----------------------------------------------------------------------------
  // Class: lane_agent
  //
  // Lane agent verifying injected `cfg` and forwarding it to `drv`.
  //----------------------------------------------------------------------------
  class lane_agent extends uvm_agent;
    `uvm_component_utils(lane_agent)

    link_cfg    cfg = null;
    lane_driver drv;

    // Function: new
    //
    // Constructs `lane_agent` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Validates `cfg` and wires it into `drv` when active.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (cfg == null) begin
        `uvm_fatal("WIRE", {get_full_name(), ": cfg not injected"})
      end
      if (get_is_active() == UVM_ACTIVE) begin
        drv     = lane_driver::type_id::create("drv", this);
        drv.cfg = cfg;
      end
    endfunction : build_phase
  endclass : lane_agent

  //----------------------------------------------------------------------------
  // Class: link_env
  //
  // Link environment performing the sole `uvm_config_db` boundary lookup and
  // wiring `cfg` explicitly into each lane agent.
  //----------------------------------------------------------------------------
  class link_env extends uvm_env;
    `uvm_component_utils(link_env)

    link_cfg   cfg = null;
    lane_agent lanes[];

    // Function: new
    //
    // Constructs `link_env` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Retrieves `cfg` once at the boundary and injects it into all `lanes`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(link_cfg)::get(this, "", "cfg", cfg)) begin
        `uvm_fatal("CFG", "link_env needs a link_cfg from the test")
      end
      lanes = new[cfg.lanes];
      foreach (lanes[i]) begin
        lanes[i]     = lane_agent::type_id::create($sformatf("lane%0d", i), this);
        lanes[i].cfg = cfg;
      end
    endfunction : build_phase
  endclass : link_env

  //----------------------------------------------------------------------------
  // Class: link_test
  //
  // Test publishing `cfg` once on the exact scope `"env"`.
  //----------------------------------------------------------------------------
  class link_test extends uvm_test;
    `uvm_component_utils(link_test)

    link_env env;
    link_cfg cfg;

    // Function: new
    //
    // Constructs `link_test` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Constructs `cfg`, sets it on `"env"`, and creates `env`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      cfg = link_cfg::type_id::create("cfg");
      uvm_config_db#(link_cfg)::set(this, "env", "cfg", cfg);
      env = link_env::type_id::create("env", this);
    endfunction : build_phase
  endclass : link_test
endpackage : cfg_explicit_wiring_pkg
