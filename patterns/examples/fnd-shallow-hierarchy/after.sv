//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Shallow Test Hierarchy (fnd-shallow-hierarchy) — AFTER example.
// Two test levels (`base_test` -> `mc_test`); variant parameters live in a
// typed configuration table while behavioral differences live in sequences.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: fnd_shallow_hierarchy_pkg
//
// Data-driven shallow UVM test hierarchy pattern example.
//------------------------------------------------------------------------------
package fnd_shallow_hierarchy_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: mc_test_cfg
  //
  // Memory-controller configuration object holding variant parameters.
  //----------------------------------------------------------------------------
  class mc_test_cfg extends uvm_object;
    `uvm_object_utils(mc_test_cfg)

    int unsigned mem_kb     = 32'd256;
    bit          ecc_en     = 1'b0;
    int unsigned stress_len = 32'd100;
    int unsigned seed_knob  = 32'd0;

    // Function: new
    //
    // Constructs `mc_test_cfg`.
    function new(string name = "mc_test_cfg");
      super.new(name);
    endfunction : new
  endclass : mc_test_cfg

  //----------------------------------------------------------------------------
  // Class: mc_env
  //
  // Memory-controller environment retrieving `cfg` from `uvm_config_db`.
  //----------------------------------------------------------------------------
  class mc_env extends uvm_env;
    `uvm_component_utils(mc_env)

    mc_test_cfg cfg = null;

    // Function: new
    //
    // Constructs `mc_env` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Retrieves `cfg` from `uvm_config_db`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(mc_test_cfg)::get(this, "", "cfg", cfg)) begin
        `uvm_fatal("MC", "no mc_test_cfg")
      end
    endfunction : build_phase
  endclass : mc_env

  //----------------------------------------------------------------------------
  // Class: mc_seq
  //
  // Baseline memory-controller traffic sequence replaceable via factory.
  //----------------------------------------------------------------------------
  class mc_seq extends uvm_sequence;
    `uvm_object_utils(mc_seq)

    // Function: new
    //
    // Constructs `mc_seq`.
    function new(string name = "mc_seq");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Drives baseline back-to-back read traffic.
    virtual task body();
      `uvm_info("MC", "back-to-back reads", UVM_LOW)
    endtask : body
  endclass : mc_seq

  //----------------------------------------------------------------------------
  // Class: mc_stress_seq
  //
  // Stress traffic sequence substituted via factory override for stress runs.
  //----------------------------------------------------------------------------
  class mc_stress_seq extends mc_seq;
    `uvm_object_utils(mc_stress_seq)

    // Function: new
    //
    // Constructs `mc_stress_seq`.
    function new(string name = "mc_stress_seq");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Drives mixed stress traffic against memory refresh windows.
    virtual task body();
      `uvm_info("MC", "mixed traffic against refresh", UVM_LOW)
    endtask : body
  endclass : mc_stress_seq

  //----------------------------------------------------------------------------
  // Class: base_test
  //
  // Level-1 base test building <mc_env> and executing the factory-created
  // <mc_seq>.
  //----------------------------------------------------------------------------
  class base_test extends uvm_test;
    `uvm_component_utils(base_test)

    mc_env env;

    // Function: new
    //
    // Constructs `base_test` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Creates `env`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      env = mc_env::type_id::create("env", this);
    endfunction : build_phase

    // Task: run_phase
    //
    // Creates and executes `seq` (overridable via factory in full UVM).
    virtual task run_phase(uvm_phase phase);
      mc_seq seq = mc_seq::type_id::create("seq");
      super.run_phase(phase);
      seq.body();
    endtask : run_phase
  endclass : base_test

  //----------------------------------------------------------------------------
  // Class: mc_test
  //
  // Level-2 concrete test mapping the `VARIANT` string onto `cfg` fields and
  // optional sequence overrides — adding a variant adds one case row, not a
  // new subclass layer.
  //----------------------------------------------------------------------------
  class mc_test extends base_test;
    `uvm_component_utils(mc_test)

    mc_test_cfg cfg;
    string      variant = "";

    // Function: new
    //
    // Constructs `mc_test` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Populates `cfg` from `VARIANT` and publishes it to `env`.
    extern virtual function void build_phase(uvm_phase phase);
  endclass : mc_test

  function void mc_test::build_phase(uvm_phase phase);
    super.build_phase(phase);
    cfg = mc_test_cfg::type_id::create("cfg");
    if (!uvm_config_db#(string)::get(this, "", "VARIANT", variant)) begin
      `uvm_fatal("MC", "no VARIANT string set for mc_test")
    end
    case (variant)
      "mc_base": begin
        cfg.ecc_en = 1'b0;
      end
      "mc_ecc": begin
        cfg.ecc_en = 1'b1;
      end
      "mc_perf": begin
        cfg.stress_len = 32'd4000;
      end
      "mc_ecc_stress": begin
        cfg.ecc_en     = 1'b1;
        cfg.stress_len = 32'd10000;
      end
      "mc_ecc_stress_seed7": begin
        cfg.ecc_en     = 1'b1;
        cfg.stress_len = 32'd10000;
        cfg.seed_knob  = 32'd7;
      end
      default: begin
        `uvm_fatal("MC", "unknown variant string")
      end
    endcase
    uvm_config_db#(mc_test_cfg)::set(this, "env", "cfg", cfg);
  endfunction : build_phase
endpackage : fnd_shallow_hierarchy_pkg
