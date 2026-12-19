//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Typed Validated Configuration (cfg-typed-config) — Recommended AFTER implementation demonstrating UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: the config states its invariants, checks them all once before time zero,
// and records that it was checked. Negotiated state lives in its own object.
class vip_common_cfg extends uvm_object;
  `uvm_object_utils(vip_common_cfg)
  local bit    m_frozen = 0;
  int unsigned lanes     = 4;   // must be 1, 2, 4, 8 or 16
  int unsigned gen       = 5;   // 1..6
  bit          flit_mode = 0;   // legal only if gen >= 6
  // Function: new
  //
  // Constructs `vip_common_cfg`.
  function new(string name = "vip_common_cfg"); super.new(name); endfunction : new
  // Function: validate
  //
  // Executes `validate`.
  function void validate();  // Every invariant in one place: collect all violations, then fail once.
    string errs = "";
    if (!(lanes inside {1, 2, 4, 8, 16}))
      errs = {errs, $sformatf(" lanes=%0d is not 1, 2, 4, 8 or 16;", lanes)};
    if (gen < 1 || gen > 6)
      errs = {errs, $sformatf(" gen=%0d is not in 1..6;", gen)};
    if (flit_mode && gen < 6)
      errs = {errs, $sformatf(" flit_mode set with gen=%0d, needs gen >= 6;", gen)};
    if (errs != "") `uvm_fatal("CFG", {get_name(), ":", errs})
    m_frozen = 1;
  endfunction
  // Function: is_frozen
  //
  // Executes `is_frozen`.
  function bit is_frozen(); return m_frozen; endfunction : is_frozen
endclass : vip_common_cfg
//----------------------------------------------------------------------------
// Class: link_state
//
// Typed Validated Configuration (cfg-typed-config) reference class `link_state`.
//----------------------------------------------------------------------------
class link_state extends uvm_object;   // run-time facts, one writer
  `uvm_object_utils(link_state)
  bit flit_active = 0; bit cxl_active = 0;
  // Function: new
  //
  // Constructs `link_state`.
  function new(string name = "link_state"); super.new(name); endfunction : new
endclass : link_state

//----------------------------------------------------------------------------
// Class: phy_agent
//
// Typed Validated Configuration (cfg-typed-config) reference class `phy_agent`.
//----------------------------------------------------------------------------
class phy_agent extends uvm_agent;     // the one owner of link_state
  `uvm_component_utils(phy_agent)
  vip_common_cfg cfg; link_state st;
  // Function: new
  //
  // Constructs `phy_agent`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (cfg == null || st == null) `uvm_fatal("WIRE", {get_full_name(), ": cfg or st not injected"})
  endfunction
  // Task: run_phase
  //
  // UVM `run_phase` hook.
  task run_phase(uvm_phase phase);
    if (!cfg.is_frozen()) `uvm_fatal("PHY", "cfg reached run_phase unvalidated")
    #100;
    st.flit_active = cfg.flit_mode;    // negotiation writes state, never config
    st.cxl_active  = 1;
  endtask
endclass : phy_agent

//----------------------------------------------------------------------------
// Class: link_vseq
//
// Typed Validated Configuration (cfg-typed-config) reference class `link_vseq`.
//----------------------------------------------------------------------------
class link_vseq extends uvm_sequence;
  `uvm_object_utils(link_vseq)
  link_state st;
  // Function: new
  //
  // Constructs `link_vseq`.
  function new(string name = "link_vseq"); super.new(name); endfunction : new
  // Task: body
  //
  // Executes `body`.
  task body();
    wait (st.cxl_active);              // ordered read of negotiated state
    `uvm_info("VSEQ", st.flit_active ? "flit mode" : "non-flit mode", UVM_LOW)
  endtask
endclass : link_vseq

//----------------------------------------------------------------------------
// Class: link_env
//
// Typed Validated Configuration (cfg-typed-config) reference class `link_env`.
//----------------------------------------------------------------------------
class link_env extends uvm_env;
  `uvm_component_utils(link_env)
  vip_common_cfg cfg; link_state st;
  phy_agent      phy; link_vseq  vseq;
  // Function: new
  //
  // Constructs `link_env`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    cfg = vip_common_cfg::type_id::create("cfg");
    st  = link_state::type_id::create("st");
    cfg.lanes = 4;
    phy = phy_agent::type_id::create("phy", this);
    phy.cfg = cfg;
    phy.st  = st;
  endfunction
  // Function: end_of_elaboration_phase
  //
  // UVM `end_of_elaboration_phase` hook.
  function void end_of_elaboration_phase(uvm_phase phase);
    cfg.validate();                    // one call site, after build, before run
  endfunction
  // Task: run_phase
  //
  // UVM `run_phase` hook.
  task run_phase(uvm_phase phase);
    vseq = link_vseq::type_id::create("vseq");
    vseq.st = st;                      // the sequence never sees the config
    vseq.body();                       // stub has no sequencer; start() elided
  endtask
endclass : link_env
