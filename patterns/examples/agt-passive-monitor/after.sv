//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Passive Monitor (agt-passive-monitor) — Recommended AFTER implementation demonstrating UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: the monitor only samples and publishes. i2c_responder subscribes to the
// analysis port and owns every write, the ack_n pin and the ready flag alike, and
// i2c_env puts a second agent on the same pins passive, so two monitors observe it.
interface i2c_if(input logic scl); logic sda; logic ack_n; endinterface
//----------------------------------------------------------------------------
// Class: i2c_item
//
// Passive Monitor (agt-passive-monitor) reference class `i2c_item`.
//----------------------------------------------------------------------------
class i2c_item extends uvm_sequence_item;
  `uvm_object_utils(i2c_item)
  bit [6:0] addr; bit is_write;                  // is_write carries the R/W bit
  // Function: new
  //
  // Constructs `i2c_item`.
  function new(string name = "i2c_item"); super.new(name); endfunction : new
endclass : i2c_item
//----------------------------------------------------------------------------
// Class: i2c_monitor
//
// Passive Monitor (agt-passive-monitor) reference class `i2c_monitor`.
//----------------------------------------------------------------------------
class i2c_monitor extends uvm_monitor;
  `uvm_component_utils(i2c_monitor)
  virtual i2c_if vif; uvm_analysis_port#(i2c_item) ap;   // KEY MOVE: the only way out
  // Function: new
  //
  // Constructs `i2c_monitor`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    ap = new("ap", this);
    if (!uvm_config_db#(virtual i2c_if)::get(this, "", "vif", vif)) `uvm_fatal("VIF", "no vif")
  endfunction
  // Reads vif, assigns nothing to it, and holds no handle on a config object.
  task run_phase(uvm_phase phase);
    i2c_item it;
    forever begin  // sda falls, a transfer starts; publish once the address phase is in
      @(negedge vif.sda); it = i2c_item::type_id::create("it");
      for (int i = 6; i >= 0; i--) begin @(posedge vif.scl); it.addr[i] = vif.sda; end
      @(posedge vif.scl); it.is_write = vif.sda; ap.write(it);
    end
  endtask
endclass : i2c_monitor
// KEY MOVE: the response is its own component, the only one here that writes vif.
class i2c_responder extends uvm_driver#(i2c_item);
  `uvm_component_utils(i2c_responder)
  uvm_analysis_imp#(i2c_item, i2c_responder) imp; virtual i2c_if vif;
  bit [6:0] addr = 7'h2A; bit [7:0] rsp_data = 8'hA5; bit addressed;  // was i2c_cfg.ready
  // Function: new
  //
  // Constructs `i2c_responder`.
  function new(string name, uvm_component parent);
    super.new(name, parent); imp = new("imp", this);
  endfunction
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual i2c_if)::get(this, "", "vif", vif)) `uvm_fatal("VIF", "no vif")
  endfunction
  // Function: write
  //
  // Executes `write`.
  function void write(i2c_item it); if (it.addr == addr) addressed = 1'b1; endfunction : write
  // Task: run_phase
  //
  // UVM `run_phase` hook.
  task run_phase(uvm_phase phase);
    forever begin
      wait (addressed == 1'b1);
      @(negedge vif.scl); vif.ack_n <= 1'b0;
      @(negedge vif.scl); vif.ack_n <= 1'b1;
      for (int i = 7; i >= 0; i--) begin @(negedge vif.scl); vif.sda <= rsp_data[i]; end
      addressed = 1'b0;
    end
  endtask
endclass : i2c_responder
//----------------------------------------------------------------------------
// Class: i2c_agent
//
// Passive Monitor (agt-passive-monitor) reference class `i2c_agent`.
//----------------------------------------------------------------------------
class i2c_agent extends uvm_agent;
  `uvm_component_utils(i2c_agent)
  i2c_monitor mon; i2c_responder rsp;
  // Function: new
  //
  // Constructs `i2c_agent`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    mon = i2c_monitor::type_id::create("mon", this);          // always built
    if (is_active == UVM_ACTIVE) rsp = i2c_responder::type_id::create("rsp", this);
  endfunction
  // Function: connect_phase
  //
  // UVM `connect_phase` hook.
  function void connect_phase(uvm_phase phase);
    if (is_active == UVM_ACTIVE) mon.ap.connect(rsp.imp);
  endfunction
endclass : i2c_agent
//----------------------------------------------------------------------------
// Class: i2c_env
//
// Passive Monitor (agt-passive-monitor) reference class `i2c_env`.
//----------------------------------------------------------------------------
class i2c_env extends uvm_env;
  `uvm_component_utils(i2c_env)
  i2c_agent blk_agt; i2c_agent soc_agt;
  // Function: new
  //
  // Constructs `i2c_env`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    blk_agt = i2c_agent::type_id::create("blk_agt", this);
    soc_agt = i2c_agent::type_id::create("soc_agt", this);
    soc_agt.is_active = UVM_PASSIVE;   // assigned before the child's build_phase runs
  endfunction
endclass : i2c_env
// soc_agt builds a monitor and no responder, so the second pair of eyes on these
// pins assigns nothing and the bus is still answered once.
