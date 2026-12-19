//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Documented Extension Point (agt-extension-point) — Recommended AFTER implementation demonstrating UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: two named virtual hooks are the whole extension contract. No callback base class,
// no queue, no registration site.
class axi_item extends uvm_sequence_item;
  `uvm_object_utils(axi_item)
  bit [7:0] addr; bit [7:0] data; bit [1:0] resp;
  // Function: new
  //
  // Constructs `axi_item`.
  function new(string name = "axi_item"); super.new(name); endfunction : new
endclass : axi_item
// KEY MOVE: the extension-point table. These two methods are the supported way to change this
// driver, and nothing else in the class is a promise to anyone outside it. They are the two
// hooks the before side's callbacks actually override; the other five are gone.
//
//   hook      when it is called                         what it may change
//   --------  ----------------------------------------  ------------------
//   on_beat   once per data beat, after it.data is set  it.data
//   on_resp   once per burst, after the response phase  it.resp
//
class axi_driver extends uvm_driver#(axi_item);
  `uvm_component_utils(axi_driver)
  bit [1:0] resp_in = 2'b00;
  // Function: new
  //
  // Constructs `axi_driver`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Called once per data beat after it.data is set; may change it.data; default empty.
  virtual function void on_beat(axi_item it); endfunction : on_beat
  // Called after the response is sampled, ok when resp is OKAY; may change it.resp; empty default.
  virtual function void on_resp(axi_item it, bit ok); endfunction : on_resp
  // Task: run_phase
  //
  // UVM `run_phase` hook.
  task run_phase(uvm_phase phase);
    axi_item it = axi_item::type_id::create("it");
    forever begin
      it.addr = 8'hA0; #10;                                         // address phase
      for (int b = 0; b < 4; b++) begin #10; it.data = 8'(b); on_beat(it); end
      #10; it.resp = resp_in;                                       // response phase
      on_resp(it, it.resp == 2'b00);
    end
  endtask
endclass : axi_driver
// KEY MOVE: a user extends by overriding one hook. The subclass names the one thing it
// disagrees with and inherits every later fix to everything else. It replaces axi_err_cb.
class axi_driver_err_inject extends axi_driver;
  `uvm_component_utils(axi_driver_err_inject)
  // Function: new
  //
  // Constructs `axi_driver_err_inject`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: on_beat
  //
  // Executes `on_beat`.
  function void on_beat(axi_item it); it.data = it.data ^ 8'hFF; endfunction : on_beat
endclass : axi_driver_err_inject
//----------------------------------------------------------------------------
// Class: axi_err_test
//
// Documented Extension Point (agt-extension-point) reference class `axi_err_test`.
//----------------------------------------------------------------------------
class axi_err_test extends uvm_test;
  `uvm_component_utils(axi_err_test)
  axi_driver drv;
  // Function: new
  //
  // Constructs `axi_err_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    drv = axi_driver_err_inject::type_id::create("drv", this);
  endfunction
endclass : axi_err_test
// Where the driver is built inside a vendor environment the test cannot edit, real UVM makes
// the same swap with set_type_override_by_type(axi_driver::get_type(),
// axi_driver_err_inject::get_type()). The stub has no override API and its get_type() returns
// null, so axi_err_test constructs the variant directly, which is the half that compiles.
