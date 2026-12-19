`include "uvm_macros.svh"
import uvm_pkg::*;
// BEFORE: every knob is a separate config_db scalar, set with a wildcard path
// and pulled independently by driver, monitor and agent.
class bus_driver extends uvm_driver;
  `uvm_component_utils(bus_driver)
  int unsigned max_outstanding; bit          pipelined; int unsigned idle_cycles;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(int unsigned)::get(this, "", "max_outstanding", max_outstanding))
      `uvm_fatal("CFG", "max_outstanding not set")
    if (!uvm_config_db#(bit)::get(this, "", "pipelined", pipelined)) pipelined = 0;
    void'(uvm_config_db#(int unsigned)::get(this, "", "idle_cycles", idle_cycles));
  endfunction
endclass
class bus_monitor extends uvm_monitor;
  `uvm_component_utils(bus_monitor)
  bit pipelined = 1; bit check_protocol; int unsigned max_outstanding;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    void'(uvm_config_db#(bit)::get(this, "", "pipelined", pipelined));
    void'(uvm_config_db#(bit)::get(this, "", "check_protocol", check_protocol));
    void'(uvm_config_db#(int unsigned)::get(this, "", "max_outstanding", max_outstanding));
  endfunction
endclass
class bus_agent extends uvm_agent;
  `uvm_component_utils(bus_agent)
  bus_driver drv; bus_monitor mon;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    void'(uvm_config_db#(uvm_active_passive_enum)::get(this, "", "is_active", is_active));
    mon = bus_monitor::type_id::create("mon", this);
    if (is_active == UVM_ACTIVE) drv = bus_driver::type_id::create("drv", this);
  endfunction
endclass
class bus_env extends uvm_env;
  `uvm_component_utils(bus_env)
  bus_agent agt;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    // Five sets, wildcard scope: every component under this env matches every key.
    uvm_config_db#(int unsigned)::set(this, "*", "max_outstanding", 16);
    uvm_config_db#(bit)::set(this, "*", "pipelined", 1);
    uvm_config_db#(int unsigned)::set(this, "*", "idle_cycles", 2);
    uvm_config_db#(bit)::set(this, "*", "check_protocol", 1);
    uvm_config_db#(uvm_active_passive_enum)::set(this, "*", "is_active", UVM_ACTIVE);
    agt = bus_agent::type_id::create("agt", this);
  endfunction
endclass
