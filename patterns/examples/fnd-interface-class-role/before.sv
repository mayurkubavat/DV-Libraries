//------------------------------------------------------------------------------
//
// FILE: before.sv
//
// Interface-Class Role Contract (fnd-interface-class-role) — Intentional BEFORE smell baseline documented with UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
//----------------------------------------------------------------------------
// Class: tb_component_base
//
// BEFORE: one project base class carries every capability any component might
// offer. Each component inherits all three and plays one or two of them, so the
// rest are written out as stubs and the registry calls them anyway.
//----------------------------------------------------------------------------
class tb_component_base extends uvm_component;
  `uvm_component_utils(tb_component_base)
  // Function: new
  //
  // Constructs `tb_component_base`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  // Three unrelated capabilities on one base, each with an empty default.
  virtual function void on_reset(); endfunction
  // Function: dump
  //
  // Executes `dump`.
  virtual function string dump(); return ""; endfunction
  virtual function void tick(); endfunction
endclass
//----------------------------------------------------------------------------
// Class: pkt_driver
//
// Extending the base spends the one parent slot the language allows, so this
// driver cannot also extend uvm_driver#(REQ).
//----------------------------------------------------------------------------
class pkt_driver extends tb_component_base;
  `uvm_component_utils(pkt_driver)
  int unsigned cycles;
  // Function: new
  //
  // Constructs `pkt_driver`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void on_reset(); cycles = 0; endfunction
  virtual function void tick(); cycles++; endfunction
  // Function: dump
  //
  // Executes `dump`.
  virtual function string dump(); return ""; endfunction  // STUB: nothing to dump
endclass
//----------------------------------------------------------------------------
// Class: pkt_monitor
//
// Anti-pattern baseline class `pkt_monitor` for Interface-Class Role Contract (fnd-interface-class-role).
//----------------------------------------------------------------------------
class pkt_monitor extends tb_component_base;
  `uvm_component_utils(pkt_monitor)
  int unsigned seen;
  // Function: new
  //
  // Constructs `pkt_monitor`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void on_reset(); seen = 0; endfunction
  virtual function string dump(); return $sformatf("seen=%0d", seen); endfunction
  // Function: tick
  //
  // Executes `tick`.
  virtual function void tick(); endfunction  // STUB: this monitor has no clock role
endclass
//----------------------------------------------------------------------------
// Class: pkt_scoreboard
//
// Anti-pattern baseline class `pkt_scoreboard` for Interface-Class Role Contract (fnd-interface-class-role).
//----------------------------------------------------------------------------
class pkt_scoreboard extends tb_component_base;
  `uvm_component_utils(pkt_scoreboard)
  int unsigned mismatches;
  // Function: new
  //
  // Constructs `pkt_scoreboard`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void compare(bit ok); if (!ok) mismatches++; endfunction
  virtual function string dump(); return $sformatf("mismatches=%0d", mismatches); endfunction
  // Function: on_reset
  //
  // Executes `on_reset`.
  virtual function void on_reset(); endfunction  // STUB: the scoreboard survives reset
  virtual function void tick(); endfunction      // STUB: no clock role
endclass
//----------------------------------------------------------------------------
// Class: tb_registry
//
// One queue typed as the base, so the registry can only offer all three
// capabilities to every member. Four of the nine overrides above absorb calls.
//----------------------------------------------------------------------------
class tb_registry extends uvm_component;
  `uvm_component_utils(tb_registry)
  tb_component_base members[$];
  // Function: new
  //
  // Constructs `tb_registry`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void reset_all();
    foreach (members[i]) members[i].on_reset();
  endfunction
  // Function: tick_all
  //
  // Executes `tick_all`.
  function void tick_all();
    foreach (members[i]) members[i].tick();  // reaches components with no clock
  endfunction
  // Function: dump_all
  //
  // Executes `dump_all`.
  function void dump_all();
    foreach (members[i]) `uvm_info("DUMP", members[i].dump(), UVM_LOW)
  endfunction
endclass
//----------------------------------------------------------------------------
// Class: pkt_env
//
// Anti-pattern baseline class `pkt_env` for Interface-Class Role Contract (fnd-interface-class-role).
//----------------------------------------------------------------------------
class pkt_env extends uvm_env;
  `uvm_component_utils(pkt_env)
  tb_registry reg_h; pkt_driver drv; pkt_monitor mon; pkt_scoreboard sb;
  // Function: new
  //
  // Constructs `pkt_env`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    reg_h = tb_registry::type_id::create("reg_h", this);
    drv = pkt_driver::type_id::create("drv", this);
    mon = pkt_monitor::type_id::create("mon", this);
    sb = pkt_scoreboard::type_id::create("sb", this);
    // One queue, so every component signs up for every capability.
    reg_h.members.push_back(drv);
    reg_h.members.push_back(mon);
    reg_h.members.push_back(sb);
  endfunction
endclass
