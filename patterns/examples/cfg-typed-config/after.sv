//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Typed Validated Configuration (cfg-typed-config) — AFTER example.
// Static configuration states its invariants, validates once before time zero,
// and freezes; runtime negotiated link state lives in a separate <link_state>.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: cfg_typed_config_pkg
//
// Self-validating immutable configuration vs runtime state separation example.
//------------------------------------------------------------------------------
package cfg_typed_config_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: vip_common_cfg
  //
  // Static VIP configuration object validating all cross-field invariants once
  // before simulation starts.
  //----------------------------------------------------------------------------
  class vip_common_cfg extends uvm_object;
    `uvm_object_utils(vip_common_cfg)

    local bit    m_frozen  = 1'b0;
    int unsigned lanes     = 32'd4;
    int unsigned gen       = 32'd5;
    bit          flit_mode = 1'b0;

    // Function: new
    //
    // Constructs `vip_common_cfg` with valid default settings.
    function new(string name = "vip_common_cfg");
      super.new(name);
    endfunction : new

    // Function: validate
    //
    // Checks all configuration invariants, reports every violation at once,
    // and marks the object frozen.
    extern virtual function void validate();

    // Function: is_frozen
    //
    // Returns `1` after <validate> has succeeded.
    virtual function bit is_frozen();
      return m_frozen;
    endfunction : is_frozen
  endclass : vip_common_cfg

  function void vip_common_cfg::validate();
    string errs = "";
    if (!(lanes inside {32'd1, 32'd2, 32'd4, 32'd8, 32'd16})) begin
      errs = {errs, $sformatf(" lanes=%0d is not 1, 2, 4, 8 or 16;", lanes)};
    end
    if ((gen < 32'd1) || (gen > 32'd6)) begin
      errs = {errs, $sformatf(" gen=%0d is not in 1..6;", gen)};
    end
    if (flit_mode && (gen < 32'd6)) begin
      errs = {errs, $sformatf(" flit_mode set with gen=%0d, needs gen >= 6;", gen)};
    end
    if (errs != "") begin
      `uvm_fatal("CFG", {get_name(), ":", errs})
    end
    m_frozen = 1'b1;
  endfunction : validate

  //----------------------------------------------------------------------------
  // Class: link_state
  //
  // Runtime negotiated link state with a single designated writer (<phy_agent>).
  //----------------------------------------------------------------------------
  class link_state extends uvm_object;
    `uvm_object_utils(link_state)

    bit flit_active = 1'b0;
    bit cxl_active  = 1'b0;

    // Function: new
    //
    // Constructs `link_state`.
    function new(string name = "link_state");
      super.new(name);
    endfunction : new
  endclass : link_state

  //----------------------------------------------------------------------------
  // Class: phy_agent
  //
  // Physical-layer agent reading frozen <vip_common_cfg> and writing
  // negotiated status into <link_state>.
  //----------------------------------------------------------------------------
  class phy_agent extends uvm_agent;
    `uvm_component_utils(phy_agent)

    vip_common_cfg cfg = null;
    link_state     st  = null;

    // Function: new
    //
    // Constructs `phy_agent` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Verifies both `cfg` and `st` were injected prior to build.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if ((cfg == null) || (st == null)) begin
        `uvm_fatal("WIRE", {get_full_name(), ": cfg or st not injected"})
      end
    endfunction : build_phase

    // Task: run_phase
    //
    // Confirms `cfg` is frozen and publishes negotiated mode into `st`.
    virtual task run_phase(uvm_phase phase);
      super.run_phase(phase);
      if (!cfg.is_frozen()) begin
        `uvm_fatal("PHY", "cfg reached run_phase unvalidated")
      end
      #100ns;
      st.flit_active = cfg.flit_mode;
      st.cxl_active  = 1'b1;
    endtask : run_phase
  endclass : phy_agent

  //----------------------------------------------------------------------------
  // Class: link_vseq
  //
  // Virtual sequence observing negotiated state via <link_state> without
  // depending on static <vip_common_cfg>.
  //----------------------------------------------------------------------------
  class link_vseq extends uvm_sequence;
    `uvm_object_utils(link_vseq)

    link_state st = null;

    // Function: new
    //
    // Constructs `link_vseq`.
    function new(string name = "link_vseq");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Waits for CXL link activation and logs active flit mode.
    virtual task body();
      wait (st.cxl_active);
      `uvm_info("VSEQ", st.flit_active ? "flit mode" : "non-flit mode", UVM_LOW)
    endtask : body
  endclass : link_vseq

  //----------------------------------------------------------------------------
  // Class: link_env
  //
  // Environment assembling `cfg`, `st`, and `phy`, validating `cfg` once in
  // `end_of_elaboration_phase`.
  //----------------------------------------------------------------------------
  class link_env extends uvm_env;
    `uvm_component_utils(link_env)

    vip_common_cfg cfg;
    link_state     st;
    phy_agent      phy;
    link_vseq      vseq;

    // Function: new
    //
    // Constructs `link_env` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Creates `cfg`, `st`, and `phy`, injecting handles explicitly.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      cfg       = vip_common_cfg::type_id::create("cfg");
      st        = link_state::type_id::create("st");
      cfg.lanes = 32'd4;
      phy       = phy_agent::type_id::create("phy", this);
      phy.cfg   = cfg;
      phy.st    = st;
    endfunction : build_phase

    // Function: end_of_elaboration_phase
    //
    // Validates and freezes `cfg` at the single post-build gate.
    virtual function void end_of_elaboration_phase(uvm_phase phase);
      super.end_of_elaboration_phase(phase);
      cfg.validate();
    endfunction : end_of_elaboration_phase

    // Task: run_phase
    //
    // Runs `vseq` with only `st` injected.
    virtual task run_phase(uvm_phase phase);
      super.run_phase(phase);
      vseq    = link_vseq::type_id::create("vseq");
      vseq.st = st;
      vseq.body();
    endtask : run_phase
  endclass : link_env
endpackage : cfg_typed_config_pkg
