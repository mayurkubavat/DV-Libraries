`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: one driver class. Each behaviour is an object the driver holds in a
// list and applies in turn, so any combination is composed by the environment
// without a new type and every rule has exactly one copy.
class pkt_item extends uvm_sequence_item;
  `uvm_object_utils(pkt_item)
  int unsigned gap; bit corrupt;
  function new(string name = "pkt_item"); super.new(name); endfunction
endclass
// The abstract base is the only policy type the driver names. It carries no
// factory registration because an abstract class cannot be constructed.
virtual class pkt_policy extends uvm_object;
  function new(string name = "pkt_policy"); super.new(name); endfunction
  // ref, not input: a policy may replace the item, not only mutate it.
  pure virtual task apply(ref pkt_item it);
endclass
class rate_policy extends pkt_policy;
  `uvm_object_utils(rate_policy)
  int unsigned gap_cycles = 4;
  function new(string name = "rate_policy"); super.new(name); endfunction
  virtual task apply(ref pkt_item it);
    it.gap = gap_cycles;
  endtask
endclass
class err_policy extends pkt_policy;
  `uvm_object_utils(err_policy)
  int unsigned every_n = 8; int unsigned count;
  function new(string name = "err_policy"); super.new(name); endfunction
  virtual task apply(ref pkt_item it);
    count++;  // one copy of the rule, so a fix has one place to land
    if ((count % every_n) == 0) it.corrupt = 1;
  endtask
endclass
class log_policy extends pkt_policy;
  `uvm_object_utils(log_policy)
  function new(string name = "log_policy"); super.new(name); endfunction
  virtual task apply(ref pkt_item it);
    `uvm_info("PKT", "driving packet", UVM_LOW)
  endtask
endclass
class pkt_driver extends uvm_driver#(pkt_item);
  `uvm_component_utils(pkt_driver)
  pkt_policy policies[$];  // the key move: behaviour is data, not a type
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    foreach (policies[i])
      if (policies[i] == null)
        `uvm_fatal("WIRE", {get_full_name(), ": null policy injected"})
  endfunction
  virtual task drive(pkt_item it);
    // Called through the abstract base only; order is the list order.
    foreach (policies[i]) policies[i].apply(it);
  endtask
endclass
class pkt_env extends uvm_env;
  `uvm_component_utils(pkt_env)
  pkt_driver drv;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    drv = pkt_driver::type_id::create("drv", this);
    // All three here. Any subset works, and no combination needs its own class.
    drv.policies.push_back(rate_policy::type_id::create("rate"));
    drv.policies.push_back(err_policy::type_id::create("err"));
    drv.policies.push_back(log_policy::type_id::create("log"));
  endfunction
endclass
