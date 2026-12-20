//------------------------------------------------------------------------------
//
// FILE: before.sv
//
// Documented Extension Point (agt-extension-point) — Intentional BEFORE smell baseline documented with UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
//----------------------------------------------------------------------------
// Class: axi_item
//
// BEFORE: the driver's extension surface is a callback queue. A hook costs one line to add
// and nothing to leave in, so the base class grew seven of them.
//----------------------------------------------------------------------------
class axi_item extends uvm_sequence_item;
  `uvm_object_utils(axi_item)
  bit [7:0] addr; bit [7:0] data; bit [1:0] resp;
  // Function: new
  //
  // Constructs `axi_item`.
  function new(string name = "axi_item"); super.new(name); endfunction
endclass
typedef class axi_driver;
//----------------------------------------------------------------------------
// Class: axi_cb
//
// SMELL: seven hooks. run_phase below calls three, and only two of those three have an
// overrider in this file. The last four are called by nothing and overridden by nothing.
//----------------------------------------------------------------------------
class axi_cb extends uvm_object;
  `uvm_object_utils(axi_cb)
  // Function: new
  //
  // Constructs `axi_cb`.
  function new(string name = "axi_cb"); super.new(name); endfunction
  virtual function void pre_addr(axi_driver drv, axi_item it); endfunction
  virtual function void on_beat(axi_driver drv, axi_item it); endfunction
  // Function: on_resp
  //
  // Executes `on_resp`.
  virtual function void on_resp(axi_driver drv, axi_item it); endfunction
  virtual function void pre_reset(axi_driver drv); endfunction
  virtual function void post_reset(axi_driver drv); endfunction
  // Function: pre_burst
  //
  // Executes `pre_burst`.
  virtual function void pre_burst(axi_driver drv); endfunction
  virtual function void post_burst(axi_driver drv); endfunction
endclass
//----------------------------------------------------------------------------
// Class: axi_driver
//
// Anti-pattern baseline class `axi_driver` for Documented Extension Point (agt-extension-point).
//----------------------------------------------------------------------------
class axi_driver extends uvm_driver#(axi_item);
  `uvm_component_utils(axi_driver)
  axi_cb cbs[$];
  bit [1:0] resp_in = 2'b00;
  // Function: new
  //
  // Constructs `axi_driver`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  task run_phase(uvm_phase phase);
    axi_item it = axi_item::type_id::create("it");
    forever begin
      it.addr = 8'hA0; foreach (cbs[i]) cbs[i].pre_addr(this, it);
      #10;                                                          // address phase
      for (int b = 0; b < 4; b++) begin
        #10; it.data = 8'(b); foreach (cbs[i]) cbs[i].on_beat(this, it);
      end
      #10; it.resp = resp_in; foreach (cbs[i]) cbs[i].on_resp(this, it);  // response phase
    end
  endtask
endclass
//----------------------------------------------------------------------------
// Class: axi_log_cb
//
// In a real testbench this class is tb/axi_log_cb.sv.
//----------------------------------------------------------------------------
class axi_log_cb extends axi_cb;
  `uvm_object_utils(axi_log_cb)
  bit [7:0] seen_data; bit [1:0] seen_resp;
  // Function: new
  //
  // Constructs `axi_log_cb`.
  function new(string name = "axi_log_cb"); super.new(name); endfunction
  function void on_beat(axi_driver drv, axi_item it); seen_data = it.data; endfunction
  function void on_resp(axi_driver drv, axi_item it); seen_resp = it.resp; endfunction
endclass
//----------------------------------------------------------------------------
// Class: axi_err_cb
//
// In a real testbench this class is tests/axi_err_cb.sv.
//----------------------------------------------------------------------------
class axi_err_cb extends axi_cb;
  `uvm_object_utils(axi_err_cb)
  // Function: new
  //
  // Constructs `axi_err_cb`.
  function new(string name = "axi_err_cb"); super.new(name); endfunction
  // Function: on_beat
  //
  // SMELL: this writes the field axi_log_cb above reads. Which of the two runs first is
  // settled by the phases the two registration sites sit in, not by anything either states.
  function void on_beat(axi_driver drv, axi_item it); it.data = it.data ^ 8'hFF; endfunction
endclass
//----------------------------------------------------------------------------
// Class: axi_env
//
// Anti-pattern baseline class `axi_env` for Documented Extension Point (agt-extension-point).
//----------------------------------------------------------------------------
class axi_env extends uvm_env;
  `uvm_component_utils(axi_env)
  axi_driver drv;
  // Function: new
  //
  // Constructs `axi_env`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase); drv = axi_driver::type_id::create("drv", this);
    drv.cbs.push_back(axi_log_cb::type_id::create("log_cb"));  // SMELL: registration site one
  endfunction
endclass
//----------------------------------------------------------------------------
// Class: axi_test
//
// Anti-pattern baseline class `axi_test` for Documented Extension Point (agt-extension-point).
//----------------------------------------------------------------------------
class axi_test extends uvm_test;
  `uvm_component_utils(axi_test)
  axi_env env;
  // Function: new
  //
  // Constructs `axi_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase); env = axi_env::type_id::create("env", this);
  endfunction
  // Function: end_of_elaboration_phase
  //
  // SMELL: registration site two, tests/axi_err_test.sv, in a different component from site
  // one. Nothing in axi_driver records that either callback exists or which order they run in.
  function void end_of_elaboration_phase(uvm_phase phase);
    env.drv.cbs.push_back(axi_err_cb::type_id::create("err_cb"));
  endfunction
endclass
