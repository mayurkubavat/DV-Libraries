`include "uvm_macros.svh"
import uvm_pkg::*;
// BEFORE: every combination of driver behaviours is its own subclass. Single
// inheritance cannot combine two of them, so the combination class copies a
// method body from its sibling and the two copies drift apart.
class pkt_item extends uvm_sequence_item;
  `uvm_object_utils(pkt_item)
  int unsigned gap; bit corrupt;
  function new(string name = "pkt_item"); super.new(name); endfunction
endclass
class pkt_driver extends uvm_driver#(pkt_item);
  `uvm_component_utils(pkt_driver)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  // Pin driving is elided. A subclass adds behaviour by overriding drive().
  virtual task drive(pkt_item it); endtask
endclass
class pkt_driver_rate extends pkt_driver;
  `uvm_component_utils(pkt_driver_rate)
  int unsigned gap_cycles = 4;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual task drive(pkt_item it);
    it.gap = gap_cycles;
    super.drive(it);
  endtask
endclass
class pkt_driver_err extends pkt_driver;
  `uvm_component_utils(pkt_driver_err)
  int unsigned every_n = 8; int unsigned count;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual task drive(pkt_item it);
    count++;  // FIX: count first, so packet zero is not corrupted
    if ((count % every_n) == 0) it.corrupt = 1;
    super.drive(it);
  endtask
endclass
// Single inheritance forces a choice of one parent, so this class extends
// pkt_driver_rate and CLONES the body of pkt_driver_err::drive. The fix above
// was applied to one copy only: this copy still corrupts packet zero.
class pkt_driver_rate_err extends pkt_driver_rate;
  `uvm_component_utils(pkt_driver_rate_err)
  int unsigned every_n = 8; int unsigned count;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual task drive(pkt_item it);
    if ((count % every_n) == 0) it.corrupt = 1;
    count++;
    super.drive(it);
  endtask
endclass
// Adding logging needs pkt_driver_log, pkt_driver_rate_log, pkt_driver_err_log
// and pkt_driver_rate_err_log as well: three behaviours cost eight classes.
class pkt_env extends uvm_env;
  `uvm_component_utils(pkt_env)
  pkt_driver drv;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    // Choosing a combination means naming a class.
    drv = pkt_driver_rate_err::type_id::create("drv", this);
  endfunction
endclass
