//------------------------------------------------------------------------------
//
// FILE: before.sv
//
// Passive Monitor (agt-passive-monitor) — Intentional BEFORE smell baseline documented with UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
//----------------------------------------------------------------------------
// Interface: i2c_if
//
// BEFORE: the monitor answers the bus. i2c_monitor decodes the address phase and
// publishes the item, then pulls ack_n low itself and raises a ready flag in the
// shared config object that i2c_driver polls. Observing and responding are one class.
//----------------------------------------------------------------------------
interface i2c_if(input logic scl); logic sda; logic ack_n; endinterface
//----------------------------------------------------------------------------
// Class: i2c_cfg
//
// Anti-pattern baseline class `i2c_cfg` for Passive Monitor (agt-passive-monitor).
//----------------------------------------------------------------------------
class i2c_cfg extends uvm_object;
  `uvm_object_utils(i2c_cfg)
  bit [6:0] addr; bit ready;    // addr is what the monitor matches, ready is what it sets
  // Function: new
  //
  // Constructs `i2c_cfg`.
  function new(string name = "i2c_cfg"); super.new(name); endfunction
endclass
//----------------------------------------------------------------------------
// Class: i2c_item
//
// Anti-pattern baseline class `i2c_item` for Passive Monitor (agt-passive-monitor).
//----------------------------------------------------------------------------
class i2c_item extends uvm_sequence_item;
  `uvm_object_utils(i2c_item)
  bit [6:0] addr; bit is_write;                  // is_write carries the R/W bit
  // Function: new
  //
  // Constructs `i2c_item`.
  function new(string name = "i2c_item"); super.new(name); endfunction
endclass
//----------------------------------------------------------------------------
// Class: i2c_monitor
//
// Anti-pattern baseline class `i2c_monitor` for Passive Monitor (agt-passive-monitor).
//----------------------------------------------------------------------------
class i2c_monitor extends uvm_monitor;
  `uvm_component_utils(i2c_monitor)
  virtual i2c_if vif; i2c_cfg cfg; uvm_analysis_port#(i2c_item) ap;
  // Function: new
  //
  // Constructs `i2c_monitor`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    ap = new("ap", this);
    if (!uvm_config_db#(virtual i2c_if)::get(this, "", "vif", vif)) `uvm_fatal("VIF", "no vif")
    if (!uvm_config_db#(i2c_cfg)::get(this, "", "cfg", cfg)) `uvm_fatal("CFG", "no cfg")
  endfunction
  // Task: run_phase
  //
  // UVM `run_phase` hook.
  task run_phase(uvm_phase phase);
    i2c_item it;
    forever begin
      @(negedge vif.sda); it = i2c_item::type_id::create("it");  // sda falls, transfer starts
      for (int i = 6; i >= 0; i--) begin @(posedge vif.scl); it.addr[i] = vif.sda; end
      @(posedge vif.scl); it.is_write = vif.sda; ap.write(it);
      if (it.addr == cfg.addr) begin
        @(negedge vif.scl); vif.ack_n <= 1'b0;   // SMELL: the monitor drives a pin
        @(negedge vif.scl); vif.ack_n <= 1'b1;   // SMELL: and releases it
        cfg.ready = 1'b1;                        // SMELL: and writes shared state
      end
    end
  endtask
endclass
//----------------------------------------------------------------------------
// Class: i2c_driver
//
// Anti-pattern baseline class `i2c_driver` for Passive Monitor (agt-passive-monitor).
//----------------------------------------------------------------------------
class i2c_driver extends uvm_driver#(i2c_item);
  `uvm_component_utils(i2c_driver)
  virtual i2c_if vif; i2c_cfg cfg; bit [7:0] rsp_data = 8'hA5;
  // Function: new
  //
  // Constructs `i2c_driver`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual i2c_if)::get(this, "", "vif", vif)) `uvm_fatal("VIF", "no vif")
    if (!uvm_config_db#(i2c_cfg)::get(this, "", "cfg", cfg)) `uvm_fatal("CFG", "no cfg")
  endfunction
  // Task: run_phase
  //
  // The driver decodes nothing of its own. It waits on the flag the monitor sets.
  task run_phase(uvm_phase phase);
    forever begin
      wait (cfg.ready == 1'b1);
      for (int i = 7; i >= 0; i--) begin @(negedge vif.scl); vif.sda <= rsp_data[i]; end
      cfg.ready = 1'b0;
    end
  endtask
endclass
//----------------------------------------------------------------------------
// Class: i2c_agent
//
// Anti-pattern baseline class `i2c_agent` for Passive Monitor (agt-passive-monitor).
//----------------------------------------------------------------------------
class i2c_agent extends uvm_agent;
  `uvm_component_utils(i2c_agent)
  i2c_monitor mon; i2c_driver drv;
  // Function: new
  //
  // Constructs `i2c_agent`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    mon = i2c_monitor::type_id::create("mon", this);
    drv = i2c_driver::type_id::create("drv", this);
  endfunction
endclass
// A second i2c_monitor on these pins, the one an SoC env would add to watch the
// same bus, would match the same address and pull ack_n low as well, so the bus
// would be answered twice. The agent never reads is_active, and building it
// passive would leave the monitor answering anyway.
