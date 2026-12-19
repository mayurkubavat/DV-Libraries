`include "uvm_macros.svh"
import uvm_pkg::*;
// BEFORE: the config_db is a global service locator. Leaves three levels deep
// pull the same handles by string; nothing in the type system says who needs what.
class link_cfg extends uvm_object;
  `uvm_object_utils(link_cfg)
  int unsigned lanes = 4;
  function new(string name = "link_cfg"); super.new(name); endfunction
endclass
class lane_driver extends uvm_driver;
  `uvm_component_utils(lane_driver)
  link_cfg cfg;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(link_cfg)::get(this, "", "link_cfg", cfg)) `uvm_fatal("CFG", "no link_cfg")
  endfunction
endclass
class lane_agent extends uvm_agent;
  `uvm_component_utils(lane_agent)
  link_cfg cfg; lane_driver drv;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(link_cfg)::get(this, "", "link_cfg", cfg)) `uvm_fatal("CFG", "no link_cfg")
    drv = lane_driver::type_id::create("drv", this);
  endfunction
endclass
class link_env extends uvm_env;
  `uvm_component_utils(link_env)
  link_cfg cfg; lane_agent lanes[];
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(link_cfg)::get(this, "", "link_cfg", cfg)) `uvm_fatal("CFG", "no link_cfg")
    lanes = new[cfg.lanes];
    foreach (lanes[i]) lanes[i] = lane_agent::type_id::create($sformatf("lane%0d", i), this);
  endfunction
endclass
class link_test extends uvm_test;
  `uvm_component_utils(link_test)
  link_env env; link_cfg cfg;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    cfg = link_cfg::type_id::create("cfg");
    uvm_config_db#(link_cfg)::set(this, "*", "link_cfg", cfg);   // one set, 2N+1 gets
    env = link_env::type_id::create("env", this);
  endfunction
endclass
