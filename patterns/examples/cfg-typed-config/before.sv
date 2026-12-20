//------------------------------------------------------------------------------
//
// FILE: before.sv
//
// Typed Validated Configuration (cfg-typed-config) — Intentional BEFORE smell baseline documented with UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
// BEFORE: one shared config object is both the build-time contract and a
// run-time message bus. Nothing validates it; a lower layer rewrites it mid-run.

//----------------------------------------------------------------------------
// Class: vip_common_cfg
//
// Anti-pattern baseline class `vip_common_cfg` for Typed Validated Configuration (cfg-typed-config).
//----------------------------------------------------------------------------
class vip_common_cfg extends uvm_object;
  `uvm_object_utils(vip_common_cfg)
  int unsigned lanes     = 4;   // must be 1, 2, 4, 8 or 16
  int unsigned gen       = 5;   // 1..6
  bit          flit_mode = 0;   // legal only if gen >= 6
  bit          cxl_mode  = 0;   // negotiated at run time, not chosen by a test
  // Function: new
  //
  // Constructs `vip_common_cfg`.
  function new(string name = "vip_common_cfg"); super.new(name); endfunction
endclass

//----------------------------------------------------------------------------
// Class: phy_agent
//
// Anti-pattern baseline class `phy_agent` for Typed Validated Configuration (cfg-typed-config).
//----------------------------------------------------------------------------
class phy_agent extends uvm_agent;
  `uvm_component_utils(phy_agent)
  vip_common_cfg cfg;
  // Function: new
  //
  // Constructs `phy_agent`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  task run_phase(uvm_phase phase);
    #100;
    cfg.flit_mode = 1;          // negotiated: rewrite the shared object
    cfg.cxl_mode  = 1;
  endtask
endclass

//----------------------------------------------------------------------------
// Class: link_vseq
//
// Anti-pattern baseline class `link_vseq` for Typed Validated Configuration (cfg-typed-config).
//----------------------------------------------------------------------------
class link_vseq extends uvm_sequence;
  `uvm_object_utils(link_vseq)
  vip_common_cfg cfg;
  // Function: new
  //
  // Constructs `link_vseq`.
  function new(string name = "link_vseq"); super.new(name); endfunction
  task body();
    #100;                       // same time step as the phy agent's write
    if (cfg.flit_mode) `uvm_info("VSEQ", "flit mode", UVM_LOW)     // unordered read
    else               `uvm_info("VSEQ", "non-flit mode", UVM_LOW)
  endtask
endclass

//----------------------------------------------------------------------------
// Class: link_env
//
// Anti-pattern baseline class `link_env` for Typed Validated Configuration (cfg-typed-config).
//----------------------------------------------------------------------------
class link_env extends uvm_env;
  `uvm_component_utils(link_env)
  vip_common_cfg cfg;
  phy_agent      phy;
  link_vseq      vseq;
  // Function: new
  //
  // Constructs `link_env`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    cfg = vip_common_cfg::type_id::create("cfg");
    cfg.lanes = 3;              // illegal, nothing notices until waveforms
    phy = phy_agent::type_id::create("phy", this);
    phy.cfg = cfg;
  endfunction
  // Task: run_phase
  //
  // UVM `run_phase` hook.
  task run_phase(uvm_phase phase);
    vseq = link_vseq::type_id::create("vseq");
    vseq.cfg = cfg;             // the same handle the phy agent writes
    vseq.body();                // stub has no sequencer; start() elided
  endtask
endclass
