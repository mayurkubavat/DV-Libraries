`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: one interface class per capability. A component extends the UVM base
// that says what it is and implements only the roles it plays, so no component
// carries a stub and the registry depends on roles rather than on a base.
interface class resettable; pure virtual function void on_reset(); endclass
interface class dumpable;   pure virtual function string dump();  endclass
interface class clockable;  pure virtual function void tick();    endclass
// The registry names roles and no component type. Each queue holds whatever
// implements one role, so no call reaches a component that cannot serve it.
class tb_registry extends uvm_component;
  `uvm_component_utils(tb_registry)
  resettable r_q[$]; dumpable d_q[$]; clockable c_q[$];
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void reset_all(); foreach (r_q[i]) r_q[i].on_reset(); endfunction
  function void tick_all(); foreach (c_q[i]) c_q[i].tick(); endfunction
  function void dump_all();
    foreach (d_q[i]) `uvm_info("DUMP", d_q[i].dump(), UVM_LOW)
  endfunction
endclass
// The key move: the parent says what the class is, the roles say what it can do.
class pkt_driver extends uvm_driver #(uvm_sequence_item) implements resettable, clockable;
  `uvm_component_utils(pkt_driver)
  tb_registry reg_h; int unsigned cycles;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (reg_h == null) `uvm_fatal("WIRE", {get_full_name(), ": no registry injected"})
    reg_h.r_q.push_back(this);
    reg_h.c_q.push_back(this);
  endfunction
  virtual function void on_reset(); cycles = 0; endfunction
  virtual function void tick(); cycles++; endfunction
endclass
class pkt_monitor extends uvm_monitor implements resettable, dumpable;
  `uvm_component_utils(pkt_monitor)
  tb_registry reg_h; int unsigned seen;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (reg_h == null) `uvm_fatal("WIRE", {get_full_name(), ": no registry injected"})
    reg_h.r_q.push_back(this);
    reg_h.d_q.push_back(this);
    // reg_h.c_q.push_back(this) is a type error: pkt_monitor is not clockable.
  endfunction
  virtual function void on_reset(); seen = 0; endfunction
  virtual function string dump(); return $sformatf("seen=%0d", seen); endfunction
endclass
// Naming a role here without writing its method is rejected by the compiler.
class pkt_scoreboard extends uvm_component implements dumpable;
  `uvm_component_utils(pkt_scoreboard)
  tb_registry reg_h; int unsigned mismatches;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void compare(bit ok); if (!ok) mismatches++; endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (reg_h == null) `uvm_fatal("WIRE", {get_full_name(), ": no registry injected"})
    reg_h.d_q.push_back(this);
  endfunction
  virtual function string dump(); return $sformatf("mismatches=%0d", mismatches); endfunction
endclass
class pkt_env extends uvm_env;
  `uvm_component_utils(pkt_env)
  tb_registry reg_h; pkt_driver drv; pkt_monitor mon; pkt_scoreboard sb;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    reg_h = tb_registry::type_id::create("reg_h", this);
    drv = pkt_driver::type_id::create("drv", this);
    mon = pkt_monitor::type_id::create("mon", this);
    sb = pkt_scoreboard::type_id::create("sb", this);
    // Injected here, read in each child's build_phase, which runs afterwards.
    drv.reg_h = reg_h; mon.reg_h = reg_h; sb.reg_h = reg_h;
  endfunction
endclass
