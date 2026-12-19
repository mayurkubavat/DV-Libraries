`include "uvm_macros.svh"
import uvm_pkg::*;
// BEFORE: one project base class carries every capability any component might
// offer. Each component inherits all three and plays one or two of them, so the
// rest are written out as stubs and the registry calls them anyway.
class tb_component_base extends uvm_component;
  `uvm_component_utils(tb_component_base)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  // Three unrelated capabilities on one base, each with an empty default.
  virtual function void on_reset(); endfunction
  virtual function string dump(); return ""; endfunction
  virtual function void tick(); endfunction
endclass
// Extending the base spends the one parent slot the language allows, so this
// driver cannot also extend uvm_driver#(REQ).
class pkt_driver extends tb_component_base;
  `uvm_component_utils(pkt_driver)
  int unsigned cycles;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void on_reset(); cycles = 0; endfunction
  virtual function void tick(); cycles++; endfunction
  virtual function string dump(); return ""; endfunction  // STUB: nothing to dump
endclass
class pkt_monitor extends tb_component_base;
  `uvm_component_utils(pkt_monitor)
  int unsigned seen;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void on_reset(); seen = 0; endfunction
  virtual function string dump(); return $sformatf("seen=%0d", seen); endfunction
  virtual function void tick(); endfunction  // STUB: this monitor has no clock role
endclass
class pkt_scoreboard extends tb_component_base;
  `uvm_component_utils(pkt_scoreboard)
  int unsigned mismatches;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void compare(bit ok); if (!ok) mismatches++; endfunction
  virtual function string dump(); return $sformatf("mismatches=%0d", mismatches); endfunction
  virtual function void on_reset(); endfunction  // STUB: the scoreboard survives reset
  virtual function void tick(); endfunction      // STUB: no clock role
endclass
// One queue typed as the base, so the registry can only offer all three
// capabilities to every member. Four of the nine overrides above absorb calls.
class tb_registry extends uvm_component;
  `uvm_component_utils(tb_registry)
  tb_component_base members[$];
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void reset_all();
    foreach (members[i]) members[i].on_reset();
  endfunction
  function void tick_all();
    foreach (members[i]) members[i].tick();  // reaches components with no clock
  endfunction
  function void dump_all();
    foreach (members[i]) `uvm_info("DUMP", members[i].dump(), UVM_LOW)
  endfunction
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
    // One queue, so every component signs up for every capability.
    reg_h.members.push_back(drv);
    reg_h.members.push_back(mon);
    reg_h.members.push_back(sb);
  endfunction
endclass
