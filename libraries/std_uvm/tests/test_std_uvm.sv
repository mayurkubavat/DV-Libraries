//------------------------------------------------------------------------------
//
// FILE: test_std_uvm.sv
//
// std_uvm unit testbench — Standalone verification harness for <std_uvm>.
//
//------------------------------------------------------------------------------

package std_uvm_test_pkg;

  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_uvm_plusarg_pkg::*;
  import std_uvm_config_pkg::*;
  import std_uvm_pkg::*;
  `include "uvm_macros.svh"

  time               g_a_start = 0;
  time               g_a_end   = 0;
  time               g_b_start = 0;
  time               g_b_end   = 0;
  time               g_c_start = 0;
  time               g_c_end   = 0;
  uvm_sequencer_base g_a_sqr;
  uvm_sequencer_base g_b_sqr;
  uvm_sequencer_base g_c_sqr;

  //----------------------------------------------------------------------------
  // Class: seq_a
  //
  // std_uvm unit testbench reference class `seq_a`.
  //----------------------------------------------------------------------------
  class seq_a extends std_uvm_virtual_sequence;
    `uvm_object_utils(seq_a)

    // Function: new
    //
    // Constructs `seq_a`.
    function new(string name = "seq_a");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Executes `body`.
    virtual task body();
      g_a_start = $time;
      g_a_sqr   = m_sequencer;
      ping_heartbeat("seq_a_start");
      #80ns;
      g_a_end = $time;
    endtask : body
  endclass : seq_a

  //----------------------------------------------------------------------------
  // Class: seq_b
  //
  // std_uvm unit testbench reference class `seq_b`.
  //----------------------------------------------------------------------------
  class seq_b extends std_uvm_virtual_sequence;
    `uvm_object_utils(seq_b)

    // Function: new
    //
    // Constructs `seq_b`.
    function new(string name = "seq_b");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Executes `body`.
    virtual task body();
      g_b_start = $time;
      g_b_sqr   = m_sequencer;
      ping_heartbeat("seq_b_start");
      #80ns;
      g_b_end = $time;
    endtask : body
  endclass : seq_b

  //----------------------------------------------------------------------------
  // Class: seq_c
  //
  // std_uvm unit testbench reference class `seq_c`.
  //----------------------------------------------------------------------------
  class seq_c extends std_uvm_virtual_sequence;
    `uvm_object_utils(seq_c)

    // Function: new
    //
    // Constructs `seq_c`.
    function new(string name = "seq_c");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Executes `body`.
    virtual task body();
      g_c_start = $time;
      g_c_sqr   = m_sequencer;
      ping_heartbeat("seq_c_start");
      #80ns;
      g_c_end = $time;
    endtask : body
  endclass : seq_c

  //----------------------------------------------------------------------------
  // Class: stall_seq
  //
  // std_uvm unit testbench reference class `stall_seq`.
  //----------------------------------------------------------------------------
  class stall_seq extends std_uvm_virtual_sequence;
    `uvm_object_utils(stall_seq)

    // Function: new
    //
    // Constructs `stall_seq`.
    function new(string name = "stall_seq");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Executes `body`.
    virtual task body();
      #500ns;
    endtask : body
  endclass : stall_seq

  //----------------------------------------------------------------------------
  // Class: demo_mon
  //
  // std_uvm unit testbench reference class `demo_mon`.
  //----------------------------------------------------------------------------
  class demo_mon extends uvm_component;
    `uvm_component_utils(demo_mon)

    bit m_ping_en = 1'b0;

    // Function: new
    //
    // Constructs `demo_mon`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      m_ping_en = std_uvm_plusarg::get_bool("MON_PING_EN", 1'b0, "enable 50ns monitor pings");
    endfunction : build_phase

    // Task: run_phase
    //
    // UVM `run_phase` hook.
    virtual task run_phase(uvm_phase phase);
      super.run_phase(phase);
      if (m_ping_en) begin
        fork
          forever begin
            #50ns;
            std_uvm_heartbeat::ping(this, "mon_50ns");
          end
        join_none
      end
    endtask : run_phase
  endclass : demo_mon

  //----------------------------------------------------------------------------
  // Class: demo_env
  //
  // std_uvm unit testbench reference class `demo_env`.
  //----------------------------------------------------------------------------
  class demo_env extends std_uvm_env;
    `uvm_component_utils(demo_env)

    demo_mon mon;

    // Function: new
    //
    // Constructs `demo_env`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      m_vsqr = uvm_sequencer#(uvm_sequence_item)::type_id::create("vsqr", this);
      mon    = demo_mon::type_id::create("mon", this);
    endfunction : build_phase
  endclass : demo_env

  //----------------------------------------------------------------------------
  // Class: demo_base_test
  //
  // std_uvm unit testbench reference class `demo_base_test`.
  //----------------------------------------------------------------------------
  class demo_base_test extends std_uvm_test;
    `uvm_component_utils(demo_base_test)

    demo_env env;
    bit      m_hb_en = 1'b0;

    // Function: new
    //
    // Constructs `demo_base_test`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      m_hb_en = std_uvm_plusarg::get_bool("HB_EN", 1'b0, "enable 200ns heartbeat on env.mon");
      env     = demo_env::type_id::create("env", this);
    endfunction : build_phase

    // Function: end_of_elaboration_phase
    //
    // UVM `end_of_elaboration_phase` hook.
    virtual function void end_of_elaboration_phase(uvm_phase phase);
      uvm_component comps[$];
      super.end_of_elaboration_phase(phase);
      set_default_sequencer(env.get_default_sequencer());
      set_default_sequence("seq_a");
      set_drain_time(20ns);
      if (m_hb_en) begin
        comps.push_back(env.mon);
        set_heartbeat(200ns, comps, UVM_ANY_ACTIVE);
      end
    endfunction : end_of_elaboration_phase

    // Function: check_phase
    //
    // UVM `check_phase` hook.
    virtual function void check_phase(uvm_phase phase);
      uvm_sequencer_base exp_sqr;
      super.check_phase(phase);
      if (m_active_seq_spec == "seq_a;seq_b|seq_c") begin
        exp_sqr = env.get_default_sequencer();
        if ((g_a_sqr != exp_sqr) || (g_b_sqr != exp_sqr) || (g_c_sqr != exp_sqr)) begin
          `uvm_fatal("CHK", "sequences did not execute on env.vsqr")
        end
        if ((g_a_start != 0ns) || (g_a_end != 80ns)) begin
          `uvm_fatal("CHK", $sformatf("seq_a timing mismatch [%0t..%0t]", g_a_start, g_a_end))
        end
        if ((g_b_start != 80ns) || (g_c_start != 80ns)) begin
          `uvm_fatal("CHK", $sformatf("parallel start mismatch b=%0t c=%0t", g_b_start, g_c_start))
        end
        if ((g_b_end != 160ns) || (g_c_end != 160ns)) begin
          `uvm_fatal("CHK", $sformatf("parallel end mismatch b=%0t c=%0t", g_b_end, g_c_end))
        end
        if ($time != 180ns) begin
          `uvm_fatal("CHK", $sformatf("expected 20ns drain to end at 180ns, got %0t", $time))
        end
      end
    endfunction : check_phase
  endclass : demo_base_test

endpackage : std_uvm_test_pkg

//----------------------------------------------------------------------------
// Module: tb_top
//
// std_uvm unit testbench module `tb_top`.
//----------------------------------------------------------------------------
module tb_top;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_uvm_test_pkg::*;

  initial begin
    run_test();
  end
endmodule : tb_top
