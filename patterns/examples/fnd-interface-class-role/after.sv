//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Interface-Class Role Contract (fnd-interface-class-role) — Recommended AFTER implementation demonstrating UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: one interface class per capability. A component extends the UVM base
// that says what it is and implements only the roles it plays, so no component
// carries a stub and the registry depends on roles rather than on a base.
interface class resettable; pure virtual function void on_reset(); endclass
//----------------------------------------------------------------------------
// Class: dumpable
//
// Interface-Class Role Contract (fnd-interface-class-role) reference class `dumpable`.
//----------------------------------------------------------------------------
interface class dumpable;   pure virtual function string dump();  endclass
//----------------------------------------------------------------------------
// Class: clockable
//
// Interface-Class Role Contract (fnd-interface-class-role) reference class `clockable`.
//----------------------------------------------------------------------------
interface class clockable;  pure virtual function void tick();    endclass
// The registry names roles and no component type. Each queue holds whatever
// implements one role, so no call reaches a component that cannot serve it.
class tb_registry extends uvm_component;
  `uvm_component_utils(tb_registry)
  resettable r_q[$]; dumpable d_q[$]; clockable c_q[$];
  // Function: new
  //
  // Constructs `tb_registry`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: reset_all
  //
  // Executes `reset_all`.
  function void reset_all(); foreach (r_q[i]) r_q[i].on_reset(); endfunction : reset_all
  // Function: tick_all
  //
  // Executes `tick_all`.
  function void tick_all(); foreach (c_q[i]) c_q[i].tick(); endfunction : tick_all
  // Function: dump_all
  //
  // Executes `dump_all`.
  function void dump_all();
    foreach (d_q[i]) `uvm_info("DUMP", d_q[i].dump(), UVM_LOW)
  endfunction
endclass : tb_registry
// The key move: the parent says what the class is, the roles say what it can do.
class pkt_driver extends uvm_driver #(uvm_sequence_item) implements resettable, clockable;
  `uvm_component_utils(pkt_driver)
  tb_registry reg_h; int unsigned cycles;
  // Function: new
  //
  // Constructs `pkt_driver`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (reg_h == null) `uvm_fatal("WIRE", {get_full_name(), ": no registry injected"})
    reg_h.r_q.push_back(this);
    reg_h.c_q.push_back(this);
  endfunction
  // Function: on_reset
  //
  // Executes `on_reset`.
  virtual function void on_reset(); cycles = 0; endfunction : on_reset
  // Function: tick
  //
  // Executes `tick`.
  virtual function void tick(); cycles++; endfunction : tick
endclass : pkt_driver
//----------------------------------------------------------------------------
// Class: pkt_monitor
//
// Interface-Class Role Contract (fnd-interface-class-role) reference class `pkt_monitor`.
//----------------------------------------------------------------------------
class pkt_monitor extends uvm_monitor implements resettable, dumpable;
  `uvm_component_utils(pkt_monitor)
  tb_registry reg_h; int unsigned seen;
  // Function: new
  //
  // Constructs `pkt_monitor`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (reg_h == null) `uvm_fatal("WIRE", {get_full_name(), ": no registry injected"})
    reg_h.r_q.push_back(this);
    reg_h.d_q.push_back(this);
    // reg_h.c_q.push_back(this) is a type error: pkt_monitor is not clockable.
  endfunction
  // Function: on_reset
  //
  // Executes `on_reset`.
  virtual function void on_reset(); seen = 0; endfunction : on_reset
  // Function: dump
  //
  // Executes `dump`.
  virtual function string dump(); return $sformatf("seen=%0d", seen); endfunction : dump
endclass : pkt_monitor
// Naming a role here without writing its method is rejected by the compiler.
class pkt_scoreboard extends uvm_component implements dumpable;
  `uvm_component_utils(pkt_scoreboard)
  tb_registry reg_h; int unsigned mismatches;
  // Function: new
  //
  // Constructs `pkt_scoreboard`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: compare
  //
  // Executes `compare`.
  function void compare(bit ok); if (!ok) mismatches++; endfunction : compare
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (reg_h == null) `uvm_fatal("WIRE", {get_full_name(), ": no registry injected"})
    reg_h.d_q.push_back(this);
  endfunction
  // Function: dump
  //
  // Executes `dump`.
  virtual function string dump(); return $sformatf("mismatches=%0d", mismatches); endfunction : dump
endclass : pkt_scoreboard
//----------------------------------------------------------------------------
// Class: pkt_env
//
// Interface-Class Role Contract (fnd-interface-class-role) reference class `pkt_env`.
//----------------------------------------------------------------------------
class pkt_env extends uvm_env;
  `uvm_component_utils(pkt_env)
  tb_registry reg_h; pkt_driver drv; pkt_monitor mon; pkt_scoreboard sb;
  // Function: new
  //
  // Constructs `pkt_env`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    reg_h = tb_registry::type_id::create("reg_h", this);
    drv = pkt_driver::type_id::create("drv", this);
    mon = pkt_monitor::type_id::create("mon", this);
    sb = pkt_scoreboard::type_id::create("sb", this);
    // Injected here, read in each child's build_phase, which runs afterwards.
    drv.reg_h = reg_h; mon.reg_h = reg_h; sb.reg_h = reg_h;
  endfunction
endclass : pkt_env
