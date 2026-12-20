//------------------------------------------------------------------------------
//
// FILE: test_std_uvm_config.sv
//
// std_uvm_config unit testbench — Standalone verification harness for <std_uvm_config>.
//
//------------------------------------------------------------------------------

package std_cfg_test_pkg;

  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_uvm_plusarg_pkg::*;
  import std_uvm_config_pkg::*;
  `include "uvm_macros.svh"

  typedef enum bit [1:0] {
    FIXED = 2'd0,
    INCR  = 2'd1,
    WRAP  = 2'd2
  } burst_e;

  //----------------------------------------------------------------------------
  // Class: axi_sub_cfg
  //
  // std_uvm_config unit testbench reference class `axi_sub_cfg`.
  //----------------------------------------------------------------------------
  class axi_sub_cfg extends uvm_object;
    int unsigned credits = 16;

    `uvm_object_utils_begin(axi_sub_cfg)
      `uvm_field_int(credits, UVM_DEFAULT)
    `uvm_object_utils_end

    // Function: new
    //
    // Constructs `axi_sub_cfg`.
    function new(string name = "sub_cfg");
      super.new(name);
    endfunction : new
  endclass : axi_sub_cfg

  //----------------------------------------------------------------------------
  // Class: axi_cfg
  //
  // std_uvm_config unit testbench reference class `axi_cfg`.
  //----------------------------------------------------------------------------
  class axi_cfg extends uvm_object;
    int unsigned    num_txn    = 10;
    bit [7:0]       max_len    = 8'd64;
    burst_e         burst      = INCR;
    string          tag        = "default_tag";
    real            gain       = 1.0;
    int             signed_bias = -4;
    int unsigned    uint_knob  = 7;
    bit [15:0]      version_ro = 16'h0102;
    axi_sub_cfg     sub_cfg;

    `uvm_object_utils_begin(axi_cfg)
      `uvm_field_int(num_txn, UVM_DEFAULT)
      `uvm_field_int(max_len, UVM_DEFAULT)
      `uvm_field_enum(burst_e, burst, UVM_DEFAULT)
      `uvm_field_string(tag, UVM_DEFAULT)
      `uvm_field_real(gain, UVM_DEFAULT)
      `uvm_field_int(signed_bias, UVM_DEFAULT)
      `uvm_field_int(uint_knob, UVM_DEFAULT)
      `uvm_field_int(version_ro, UVM_DEFAULT | UVM_READONLY)
      `uvm_field_object(sub_cfg, UVM_DEFAULT)
    `uvm_object_utils_end

    // Function: new
    //
    // Constructs `axi_cfg`.
    function new(string name = "cfg");
      super.new(name);
      sub_cfg = axi_sub_cfg::type_id::create("sub_cfg");
    endfunction : new
  endclass : axi_cfg

  //----------------------------------------------------------------------------
  // Class: axi_env
  //
  // std_uvm_config unit testbench reference class `axi_env`.
  //----------------------------------------------------------------------------
  class axi_env extends uvm_env;
    `uvm_component_utils(axi_env)

    axi_cfg cfg;

    // Function: new
    //
    // Constructs `axi_env`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      cfg = std_uvm_config_db#(axi_cfg)::get(this, "", "cfg");
      void'(std_uvm_config::apply(cfg, this));
      if (std_uvm_plusarg::get_bool("NEG_CHECK_PRESERVED", 1'b0, "verify rejected overrides preserve defaults")) begin
        if (cfg.max_len != 8'd64) `uvm_fatal("CHK", $sformatf("max_len corrupted to %0d", cfg.max_len))
        if (cfg.burst != INCR) `uvm_fatal("CHK", $sformatf("burst corrupted to %s", cfg.burst.name()))
        if (cfg.version_ro != 16'h0102) `uvm_fatal("CHK", $sformatf("version_ro mutated to 0x%0h", cfg.version_ro))
      end
    endfunction : build_phase
  endclass : axi_env

  //----------------------------------------------------------------------------
  // Class: std_uvm_config_pos_test
  //
  // std_uvm_config unit testbench reference class `std_uvm_config_pos_test`.
  //----------------------------------------------------------------------------
  class std_uvm_config_pos_test extends uvm_test;
    `uvm_component_utils(std_uvm_config_pos_test)

    axi_env env;
    axi_cfg cfg;

    // Function: new
    //
    // Constructs `std_uvm_config_pos_test`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      int unsigned     pa_num;
      longint          pa_off;
      longint unsigned pa_addr;
      bit              pa_fast;
      burst_e          pa_mode;
      real             pa_scale;
      time             pa_to;
      longint unsigned pa_ps;
      string           pa_lanes[$];

      super.build_phase(phase);
      std_uvm_plusarg::allow_arg("EXTRA_OK");
      std_uvm_plusarg::allow_prefix("SIM_");

      pa_num   = std_uvm_plusarg::get_u32("NUM_TXN", 10, 1, 1000, "transaction count");
      pa_off   = std_uvm_plusarg::get_i64("SIGNED_OFF", 0, -100, 100, "signed offset");
      pa_addr  = std_uvm_plusarg::get_u64("BASE_ADDR", 64'h0, "64b base address");
      pa_fast  = std_uvm_plusarg::get_bool("FAST", 1'b0, "fast mode");
      pa_mode  = std_uvm_plusarg_enum#(burst_e)::get("MODE", FIXED, "burst mode");
      pa_scale = std_uvm_plusarg::get_real("SCALE", 1.0, "clock scale");
      pa_to    = std_uvm_plusarg::get_time("TIMEOUT", 10ns, "watchdog");
      pa_ps    = std_uvm_plusarg::get_time_ps("FINE_DELAY", 0, "sub-ns skew");
      std_uvm_plusarg::get_list("LANES", pa_lanes, ",");

      if (pa_num != 250) `uvm_fatal("CHK", $sformatf("NUM_TXN=%0d != 250", pa_num))
      if (pa_off != -42) `uvm_fatal("CHK", $sformatf("SIGNED_OFF=%0d != -42", pa_off))
      if (pa_addr != 64'h80_0000_1234) `uvm_fatal("CHK", $sformatf("BASE_ADDR=0x%0h", pa_addr))
      if (!pa_fast) `uvm_fatal("CHK", "FAST != 1")
      if (pa_mode != WRAP) `uvm_fatal("CHK", $sformatf("MODE=%s != WRAP", pa_mode.name()))
      if ($realtobits(pa_scale) != $realtobits(1.5)) `uvm_fatal("CHK", "SCALE != 1.5")
      if (pa_to != 250_000ns) `uvm_fatal("CHK", $sformatf("TIMEOUT=%0t != 250000ns", pa_to))
      if (pa_ps != 64'd750) `uvm_fatal("CHK", $sformatf("FINE_DELAY=%0dps != 750ps", pa_ps))
      if (pa_lanes.size() != 4 || pa_lanes[2] != "2") `uvm_fatal("CHK", "LANES mismatch")

      cfg = axi_cfg::type_id::create("cfg");
      std_uvm_config_db#(axi_cfg)::set(this, "env", "cfg", cfg);
      uvm_config_db#(real)::set(this, "env.cfg", "gain", 2.5);
      uvm_config_db#(int)::set(this, "env.cfg", "signed_bias", -19);
      uvm_config_db#(int unsigned)::set(this, "env.cfg", "uint_knob", 32'd4096);
      env = axi_env::type_id::create("env", this);
    endfunction : build_phase

    // Function: start_of_simulation_phase
    //
    // UVM `start_of_simulation_phase` hook.
    virtual function void start_of_simulation_phase(uvm_phase phase);
      axi_cfg opt_missing;
      super.start_of_simulation_phase(phase);
      opt_missing = std_uvm_config_db#(axi_cfg)::get_opt(this, "env", "optional_cfg", null);
      if (opt_missing != null) `uvm_fatal("CHK", "expected null optional_cfg")

      if (env.cfg.num_txn != 50) `uvm_fatal("CHK", $sformatf("num_txn=%0d != 50", env.cfg.num_txn))
      if (env.cfg.max_len != 8'd200) `uvm_fatal("CHK", $sformatf("max_len=%0d != 200", env.cfg.max_len))
      if (env.cfg.burst != WRAP) `uvm_fatal("CHK", $sformatf("burst=%s != WRAP", env.cfg.burst.name()))
      if (env.cfg.tag != "pcie_gen5") `uvm_fatal("CHK", $sformatf("tag=%s != pcie_gen5", env.cfg.tag))
      if ($realtobits(env.cfg.gain) != $realtobits(2.5)) `uvm_fatal("CHK", "gain != 2.5")
      if (env.cfg.signed_bias != -19) `uvm_fatal("CHK", "signed_bias != -19")
      if (env.cfg.uint_knob != 32'd4096) `uvm_fatal("CHK", "uint_knob != 4096")
      if (env.cfg.version_ro != 16'h0102) `uvm_fatal("CHK", "version_ro mutated")
      if (env.cfg.sub_cfg.credits != 32) `uvm_fatal("CHK", "sub_cfg.credits != 32")

      if (std_uvm_config::check_all_used(1'b1) != 0) `uvm_fatal("CHK", "unexpected unused cfg")
      if (std_uvm_plusarg::check_unused(1'b1) != 0) `uvm_fatal("CHK", "unexpected unused plusarg")
      std_uvm_plusarg::report(UVM_LOW);
    endfunction : start_of_simulation_phase
  endclass : std_uvm_config_pos_test

  //----------------------------------------------------------------------------
  // Class: std_uvm_config_neg_test
  //
  // std_uvm_config unit testbench reference class `std_uvm_config_neg_test`.
  //----------------------------------------------------------------------------
  class std_uvm_config_neg_test extends uvm_test;
    `uvm_component_utils(std_uvm_config_neg_test)

    axi_env env;
    axi_cfg cfg;

    // Function: new
    //
    // Constructs `std_uvm_config_neg_test`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      void'(std_uvm_plusarg::get_u32("NUM_TXN", 10, 1, 1000, "transaction count"));
      void'(std_uvm_plusarg_enum#(burst_e)::get("MODE", INCR, "burst mode"));

      cfg = axi_cfg::type_id::create("cfg");
      std_uvm_config_db#(axi_cfg)::set(this, "env", "cfg", cfg);
      env = axi_env::type_id::create("env", this);
    endfunction : build_phase

    // Function: start_of_simulation_phase
    //
    // UVM `start_of_simulation_phase` hook.
    virtual function void start_of_simulation_phase(uvm_phase phase);
      super.start_of_simulation_phase(phase);
      if (env.cfg.max_len != 8'd64) begin
        `uvm_fatal("CHK", $sformatf("max_len corrupted to %0d", env.cfg.max_len))
      end
      if (env.cfg.burst != INCR) begin
        `uvm_fatal("CHK", $sformatf("burst corrupted to %s", env.cfg.burst.name()))
      end
      if (env.cfg.version_ro != 16'h0102) begin
        `uvm_fatal("CHK", $sformatf("version_ro mutated to 0x%0h", env.cfg.version_ro))
      end
      void'(std_uvm_config::check_all_used(1'b1));
      void'(std_uvm_plusarg::check_unused(1'b1));
    endfunction : start_of_simulation_phase
  endclass : std_uvm_config_neg_test

endpackage : std_cfg_test_pkg

//----------------------------------------------------------------------------
// Module: tb_top
//
// std_uvm_config unit testbench module `tb_top`.
//----------------------------------------------------------------------------
module tb_top;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_cfg_test_pkg::*;

  initial begin
    run_test();
  end
endmodule : tb_top
