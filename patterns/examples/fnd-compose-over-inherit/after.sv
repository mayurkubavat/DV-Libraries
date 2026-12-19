//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Composition over Inheritance (fnd-compose-over-inherit) — AFTER example.
// One driver class holds a list of composable <pkt_policy> objects applied in
// order, eliminating combinatorial subclass hierarchies.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: fnd_compose_over_inherit_pkg
//
// Composable driver policy list pattern example.
//------------------------------------------------------------------------------
package fnd_compose_over_inherit_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: pkt_item
  //
  // Packet transaction carrying inter-packet `gap` and `corrupt` flag.
  //----------------------------------------------------------------------------
  class pkt_item extends uvm_sequence_item;
    `uvm_object_utils(pkt_item)

    int unsigned gap     = 32'd0;
    bit          corrupt = 1'b0;

    // Function: new
    //
    // Constructs a `pkt_item`.
    function new(string name = "pkt_item");
      super.new(name);
    endfunction : new

    // Function: do_copy
    //
    // Copies `gap` and `corrupt` from ~rhs~.
    virtual function void do_copy(uvm_object rhs);
      pkt_item rhs_t;
      super.do_copy(rhs);
      if ($cast(rhs_t, rhs)) begin
        gap     = rhs_t.gap;
        corrupt = rhs_t.corrupt;
      end
    endfunction : do_copy

    // Function: do_compare
    //
    // Compares `gap` and `corrupt` against ~rhs~.
    virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
      pkt_item rhs_t;
      if (!$cast(rhs_t, rhs)) begin
        return 1'b0;
      end
      return super.do_compare(rhs, comparer) &&
             (gap == rhs_t.gap) && (corrupt == rhs_t.corrupt);
    endfunction : do_compare

    // Function: convert2string
    //
    // Formats `gap` and `corrupt` for log output.
    virtual function string convert2string();
      return $sformatf("gap=%0d corrupt=%0b", gap, corrupt);
    endfunction : convert2string
  endclass : pkt_item

  //----------------------------------------------------------------------------
  // Class: pkt_policy
  //
  // Abstract policy base class applied sequentially by <pkt_driver>.
  //----------------------------------------------------------------------------
  virtual class pkt_policy extends uvm_object;
    // Function: new
    //
    // Constructs a `pkt_policy` base object.
    function new(string name = "pkt_policy");
      super.new(name);
    endfunction : new

    // Task: apply
    //
    // Mutates or replaces ~it~ according to this policy's rule.
    pure virtual task apply(ref pkt_item it);
  endclass : pkt_policy

  //----------------------------------------------------------------------------
  // Class: rate_policy
  //
  // Policy setting the inter-packet gap to `gap_cycles`.
  //----------------------------------------------------------------------------
  class rate_policy extends pkt_policy;
    `uvm_object_utils(rate_policy)

    int unsigned gap_cycles = 32'd4;

    // Function: new
    //
    // Constructs `rate_policy`.
    function new(string name = "rate_policy");
      super.new(name);
    endfunction : new

    // Task: apply
    //
    // Sets `it.gap` to `gap_cycles`.
    virtual task apply(ref pkt_item it);
      it.gap = gap_cycles;
    endtask : apply
  endclass : rate_policy

  //----------------------------------------------------------------------------
  // Class: err_policy
  //
  // Policy marking every `every_n`-th packet as corrupted (single source of
  // truth for the error-injection rule).
  //----------------------------------------------------------------------------
  class err_policy extends pkt_policy;
    `uvm_object_utils(err_policy)

    int unsigned every_n = 32'd8;
    int unsigned count   = 32'd0;

    // Function: new
    //
    // Constructs `err_policy`.
    function new(string name = "err_policy");
      super.new(name);
    endfunction : new

    // Task: apply
    //
    // Increments `count` and marks `it.corrupt` every `every_n` packets.
    virtual task apply(ref pkt_item it);
      count++;
      if ((count % every_n) == 32'd0) begin
        it.corrupt = 1'b1;
      end
    endtask : apply
  endclass : err_policy

  //----------------------------------------------------------------------------
  // Class: log_policy
  //
  // Policy emitting an informational trace record for each driven packet.
  //----------------------------------------------------------------------------
  class log_policy extends pkt_policy;
    `uvm_object_utils(log_policy)

    // Function: new
    //
    // Constructs `log_policy`.
    function new(string name = "log_policy");
      super.new(name);
    endfunction : new

    // Task: apply
    //
    // Logs the packet being driven.
    virtual task apply(ref pkt_item it);
      `uvm_info("PKT", {"driving packet: ", it.convert2string()}, UVM_LOW)
    endtask : apply
  endclass : log_policy

  //----------------------------------------------------------------------------
  // Class: pkt_driver
  //
  // Driver composing behavior from an ordered queue of <pkt_policy> handles.
  //----------------------------------------------------------------------------
  class pkt_driver extends uvm_driver#(pkt_item);
    `uvm_component_utils(pkt_driver)

    pkt_policy policies[$];

    // Function: new
    //
    // Constructs `pkt_driver` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Verifies no null policy handles were injected.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      foreach (policies[i]) begin
        if (policies[i] == null) begin
          `uvm_fatal("WIRE", {get_full_name(), ": null policy injected"})
        end
      end
    endfunction : build_phase

    // Task: drive
    //
    // Applies every attached policy in list order through <pkt_policy>.
    virtual task drive(pkt_item it);
      foreach (policies[i]) begin
        policies[i].apply(it);
      end
    endtask : drive
  endclass : pkt_driver

  //----------------------------------------------------------------------------
  // Class: pkt_env
  //
  // Environment composing rate, error, and log policies on `drv` without
  // creating a combinatorial subclass.
  //----------------------------------------------------------------------------
  class pkt_env extends uvm_env;
    `uvm_component_utils(pkt_env)

    pkt_driver drv;

    // Function: new
    //
    // Constructs `pkt_env` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Instantiates `drv` and attaches rate, error, and log policy objects.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      drv = pkt_driver::type_id::create("drv", this);
      drv.policies.push_back(rate_policy::type_id::create("rate"));
      drv.policies.push_back(err_policy::type_id::create("err"));
      drv.policies.push_back(log_policy::type_id::create("log"));
    endfunction : build_phase
  endclass : pkt_env
endpackage : fnd_compose_over_inherit_pkg
