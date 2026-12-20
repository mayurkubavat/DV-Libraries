//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Documented Extension Point (agt-extension-point) — AFTER example.
// Two named virtual hooks (`on_beat`, `on_resp`) define the entire extension
// contract with no callback base class, queue, or registration boilerplate.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: agt_extension_point_pkg
//
// Documented virtual-hook extension point example.
//------------------------------------------------------------------------------
package agt_extension_point_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: axi_item
  //
  // AXI transaction carrying address, data beat, and response code.
  //----------------------------------------------------------------------------
  class axi_item extends uvm_sequence_item;
    `uvm_object_utils(axi_item)

    bit [7:0] addr = 8'h00;
    bit [7:0] data = 8'h00;
    bit [1:0] resp = 2'b00;

    // Function: new
    //
    // Constructs an `axi_item`.
    function new(string name = "axi_item");
      super.new(name);
    endfunction : new

    // Function: do_copy
    //
    // Copies `addr`, `data`, and `resp` from ~rhs~.
    virtual function void do_copy(uvm_object rhs);
      axi_item rhs_t;
      super.do_copy(rhs);
      if ($cast(rhs_t, rhs)) begin
        addr = rhs_t.addr;
        data = rhs_t.data;
        resp = rhs_t.resp;
      end
    endfunction : do_copy

    // Function: do_compare
    //
    // Compares `addr`, `data`, and `resp` against ~rhs~.
    virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
      axi_item rhs_t;
      if (!$cast(rhs_t, rhs)) begin
        return 1'b0;
      end
      return super.do_compare(rhs, comparer) &&
             (addr == rhs_t.addr) && (data == rhs_t.data) && (resp == rhs_t.resp);
    endfunction : do_compare

    // Function: convert2string
    //
    // Formats transaction fields for diagnostic logging.
    virtual function string convert2string();
      return $sformatf("addr=0x%02h data=0x%02h resp=%02b", addr, data, resp);
    endfunction : convert2string
  endclass : axi_item

  //----------------------------------------------------------------------------
  // Class: axi_driver
  //
  // AXI driver exposing two documented extension hooks and nothing else:
  //
  //   on_beat - Called once per data beat after `it.data` is set; may modify
  //             `it.data`.
  //   on_resp - Called once per burst after response sampling; may modify
  //             `it.resp`.
  //----------------------------------------------------------------------------
  class axi_driver extends uvm_driver#(axi_item);
    `uvm_component_utils(axi_driver)

    localparam int unsigned BEATS_PER_BURST = 32'd4;

    protected bit [1:0] m_resp_in = 2'b00;

    // Function: new
    //
    // Constructs `axi_driver` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: on_beat
    //
    // Extension hook invoked once per data beat after `it.data` is set.
    virtual function void on_beat(axi_item it);
      void'(it);
    endfunction : on_beat

    // Function: on_resp
    //
    // Extension hook invoked after response sampling (~ok~ indicates OKAY).
    virtual function void on_resp(axi_item it, bit ok);
      void'(it);
      void'(ok);
    endfunction : on_resp

    // Task: run_phase
    //
    // Drives address, four data beats (calling `on_beat`), and response phase
    // (calling `on_resp`).
    virtual task run_phase(uvm_phase phase);
      axi_item it = axi_item::type_id::create("it");
      super.run_phase(phase);
      forever begin
        it.addr = 8'hA0;
        #10ns;
        for (int unsigned b = 32'd0; b < BEATS_PER_BURST; b++) begin
          #10ns;
          it.data = 8'(b);
          on_beat(it);
        end
        #10ns;
        it.resp = m_resp_in;
        on_resp(it, (it.resp == 2'b00));
      end
    endtask : run_phase
  endclass : axi_driver

  //----------------------------------------------------------------------------
  // Class: axi_driver_err_inject
  //
  // Subclass overriding only <axi_driver::on_beat> to invert beat data,
  // inheriting all other driver behavior cleanly.
  //----------------------------------------------------------------------------
  class axi_driver_err_inject extends axi_driver;
    `uvm_component_utils(axi_driver_err_inject)

    // Function: new
    //
    // Constructs `axi_driver_err_inject` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: on_beat
    //
    // Inverts `it.data` to inject a beat-level corruption error.
    virtual function void on_beat(axi_item it);
      it.data = it.data ^ 8'hFF;
    endfunction : on_beat
  endclass : axi_driver_err_inject

  //----------------------------------------------------------------------------
  // Class: axi_err_test
  //
  // Test instantiating <axi_driver_err_inject> (in full UVM, applied via
  // `set_type_override_by_type` inside an enclosing environment).
  //----------------------------------------------------------------------------
  class axi_err_test extends uvm_test;
    `uvm_component_utils(axi_err_test)

    axi_driver drv;

    // Function: new
    //
    // Constructs `axi_err_test` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Constructs the error-injecting driver variant.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      drv = axi_driver_err_inject::type_id::create("drv", this);
    endfunction : build_phase
  endclass : axi_err_test
endpackage : agt_extension_point_pkg
