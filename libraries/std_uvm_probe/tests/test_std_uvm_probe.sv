//------------------------------------------------------------------------------
// File: test_std_uvm_probe.sv
// Description: Verilator + UVM 2020.3.1 testbench for std_uvm_probe_pkg and
//              std_uvm_probe_if (signed enum, packed struct, multi-tile glob,
//              warm reset, subscriber streaming, timeout, and stuck detection).
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

package std_uvm_probe_test_types_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  // Signed enum with negative values proving zero width-cast sign-extension bug!
  typedef enum int {
    MXU_ERR_FAULT = -2,
    MXU_ERR_RETRY = -1,
    MXU_IDLE      = 0,
    MXU_LOAD      = 1,
    MXU_COMPUTE   = 2,
    MXU_DRAIN     = 3
  } mxu_state_e;

  typedef struct packed {
    logic [7:0]  id;
    logic [31:0] addr;
    logic [3:0]  len;
  } axi_hdr_t;
endpackage : std_uvm_probe_test_types_pkg

//----------------------------------------------------------------------------
// Module: toy_mxu_tile
//
// std_uvm_probe unit testbench module `toy_mxu_tile`.
//----------------------------------------------------------------------------
module toy_mxu_tile (
  input  logic                                   clk,
  input  logic                                   rst_n,
  input  std_uvm_probe_test_types_pkg::mxu_state_e next_state,
  input  std_uvm_probe_test_types_pkg::axi_hdr_t   next_hdr,
  input  logic                                   stall_sig
);
  timeunit 1ns;
  timeprecision 1ps;
  import std_uvm_probe_test_types_pkg::*;

  mxu_state_e state_q;
  axi_hdr_t   hdr_q;
  logic       stall_q;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      state_q <= MXU_IDLE;
      hdr_q   <= '0;
      stall_q <= 1'b0;
    end else begin
      state_q <= next_state;
      hdr_q   <= next_hdr;
      stall_q <= stall_sig;
    end
  end
endmodule : toy_mxu_tile

//----------------------------------------------------------------------------
// Module: tb_top
//
// std_uvm_probe unit testbench module `tb_top`.
//----------------------------------------------------------------------------
module tb_top;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_uvm_probe_pkg::*;
  import std_uvm_probe_test_types_pkg::*;

  logic       clk   = 1'b0;
  logic       rst_n = 1'b0;
  mxu_state_e t0_state = MXU_IDLE;
  mxu_state_e t1_state = MXU_IDLE;
  axi_hdr_t   t0_hdr   = '0;
  axi_hdr_t   t1_hdr   = '0;
  logic       t0_stall = 1'b0;

  always #5ns clk = ~clk;

  toy_mxu_tile u_tile0 (
    .clk        (clk),
    .rst_n      (rst_n),
    .next_state (t0_state),
    .next_hdr   (t0_hdr),
    .stall_sig  (t0_stall)
  );

  toy_mxu_tile u_tile1 (
    .clk        (clk),
    .rst_n      (rst_n),
    .next_state (t1_state),
    .next_hdr   (t1_hdr),
    .stall_sig  (1'b0)
  );

  // Bind typed probes directly into both tile instances (sim-only whitebox bind).
  bind toy_mxu_tile std_uvm_probe_if #(
    .T          (mxu_state_e),
    .TYPE_LABEL ("mxu_state_e"),
    .CHECK_X    (1'b1)
  ) u_state_prb (
    .clk   (clk),
    .rst_n (rst_n),
    .sig   (state_q)
  );

  bind toy_mxu_tile std_uvm_probe_if #(
    .T          (axi_hdr_t),
    .TYPE_LABEL ("axi_hdr_t")
  ) u_hdr_prb (
    .clk   (clk),
    .rst_n (rst_n),
    .sig   (hdr_q)
  );

  std_uvm_probe_if #(
    .T                (logic),
    .TYPE_LABEL       ("stall_bit"),
    .MAX_STUCK_CYCLES (32'd4)
  ) u_stuck_prb (
    .clk   (clk),
    .rst_n (rst_n),
    .sig   (t0_stall)
  );

  //----------------------------------------------------------------------------
  // Class: probe_err_catcher
  //
  // std_uvm_probe unit testbench reference class `probe_err_catcher`.
  //----------------------------------------------------------------------------
  class probe_err_catcher extends uvm_report_catcher;
    `uvm_object_utils(probe_err_catcher)

    bit    arm        = 1'b0;
    string expect_id  = "";
    int    caught_cnt = 0;

    // Function: new
    //
    // Constructs `probe_err_catcher`.
    function new(string name = "probe_err_catcher");
      super.new(name);
    endfunction : new

    // Function: catch
    //
    // Executes `catch`.
    virtual function action_e catch();
      if (arm && (get_severity() == UVM_ERROR) && (get_id() == expect_id)) begin
        caught_cnt++;
        return CAUGHT;
      end
      return THROW;
    endfunction : catch
  endclass : probe_err_catcher

  //----------------------------------------------------------------------------
  // Class: state_probe_subscriber
  //
  // std_uvm_probe unit testbench reference class `state_probe_subscriber`.
  //----------------------------------------------------------------------------
  class state_probe_subscriber extends uvm_subscriber #(std_uvm_probe_item #(mxu_state_e));
    `uvm_component_utils(state_probe_subscriber)

    std_uvm_probe_item #(mxu_state_e) items[$];

    // Function: new
    //
    // Constructs `state_probe_subscriber`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: write
    //
    // Executes `write`.
    virtual function void write(std_uvm_probe_item #(mxu_state_e) t);
      items.push_back(t);
    endfunction : write
  endclass : state_probe_subscriber

  //----------------------------------------------------------------------------
  // Class: std_uvm_probe_test
  //
  // std_uvm_probe unit testbench reference class `std_uvm_probe_test`.
  //----------------------------------------------------------------------------
  class std_uvm_probe_test extends uvm_test;
    `uvm_component_utils(std_uvm_probe_test)

    std_uvm_probe #(mxu_state_e) state0_prb;
    std_uvm_probe #(mxu_state_e) tile_states[$];
    std_uvm_probe #(axi_hdr_t)   hdr0_prb;
    std_uvm_probe #(logic)       stuck_prb;
    state_probe_subscriber       sub;
    probe_err_catcher            catcher;

    // Function: new
    //
    // Constructs `std_uvm_probe_test`.
    function new(string name = "std_uvm_probe_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction : new

    // Function: check_cond
    //
    // Executes `check_cond`.
    function void check_cond(bit cond, string msg);
      if (!cond) begin
        `uvm_fatal("STD_UVM_PROBE_TEST", msg)
      end
    endfunction : check_cond

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      // Time-0 discovery in build_phase BEFORE any clock edge!
      check_cond(std_uvm_probe_registry::count("*") == 32'd5,
                 "Expected 5 bound probes registered before build_phase");

      state0_prb = std_uvm_probe#(mxu_state_e)::get("*u_tile0.u_state_prb");
      hdr0_prb   = std_uvm_probe#(axi_hdr_t)::get("*u_tile0.u_hdr_prb");
      stuck_prb  = std_uvm_probe#(logic)::get("*u_stuck_prb");
      std_uvm_probe#(mxu_state_e)::find("*u_tile*.u_state_prb", tile_states);

      check_cond(state0_prb != null, "state0_prb must resolve in build_phase");
      check_cond(hdr0_prb != null, "hdr0_prb must resolve in build_phase");
      check_cond(stuck_prb != null, "stuck_prb must resolve in build_phase");
      check_cond(tile_states.size() == 2, "multi-tile glob must discover 2 state probes");

      // Keep stuck_prb disabled until we explicitly test MAX_STUCK_CYCLES.
      stuck_prb.set_enabled(1'b0);

      sub     = state_probe_subscriber::type_id::create("sub", this);
      void'(state0_prb.enable_analysis_port("state0_ap", this));
      catcher = probe_err_catcher::type_id::create("catcher");
      uvm_report_cb::add(null, catcher);
    endfunction : build_phase

    // Function: connect_phase
    //
    // UVM `connect_phase` hook.
    virtual function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      state0_prb.ap.connect(sub.analysis_export);
    endfunction : connect_phase

    // Task: run_phase
    //
    // UVM `run_phase` hook.
    virtual task run_phase(uvm_phase phase);
      mxu_state_e chg_state;
      axi_hdr_t   target_hdr;

      phase.raise_objection(this, "std_uvm_probe verification");

      // 1. Negative lookup tests (missing glob, ambiguous glob, wrong type cast)
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_UVM_PROBE";
      catcher.caught_cnt = 0;
      check_cond(std_uvm_probe#(mxu_state_e)::get("*nonexistent*") == null,
                 "missing glob must return null");
      check_cond(std_uvm_probe#(mxu_state_e)::get("*u_tile*.u_state_prb") == null,
                 "ambiguous glob must return null");
      check_cond(std_uvm_probe#(axi_hdr_t)::get("*u_tile0.u_state_prb") == null,
                 "wrong type T cast must fail cleanly and return null");
      check_cond(catcher.caught_cnt == 3, "all 3 lookup/type errors must report STD_UVM_PROBE");
      catcher.arm = 1'b0;

      // 2. Release reset and test event-driven waits (including negative signed enum!)
      rst_n <= 1'b0;
      repeat (2) @(posedge clk);
      fork
        begin
          #12ns;
          rst_n <= 1'b1;
        end
      join_none
      state0_prb.wait_reset_done(32'd10);
      check_cond(!state0_prb.timed_out(), "wait_reset_done must complete without timeout");
      check_cond(state0_prb.get_reset_count() == 64'd1, "initial reset must count 1");

      // Schedule signed enum transitions: MXU_LOAD -> MXU_COMPUTE -> MXU_ERR_FAULT (-2!)
      fork
        begin
          @(posedge clk);
          t0_state <= MXU_LOAD;
          t1_state <= MXU_COMPUTE;
          @(posedge clk);
          t0_state <= MXU_COMPUTE;
          @(posedge clk);
          t0_state <= MXU_ERR_FAULT; // negative signed enum (-2)
        end
      join_none

      state0_prb.wait_change(chg_state, 32'd10);
      check_cond(!state0_prb.timed_out() && (chg_state == MXU_LOAD),
                 "wait_change must catch MXU_LOAD");

      state0_prb.wait_value(MXU_ERR_FAULT, 32'd10);
      check_cond(!state0_prb.timed_out() && (state0_prb.get_value() == MXU_ERR_FAULT),
                 "wait_value on negative signed enum MXU_ERR_FAULT (-2) must not sign-extend hang");
      check_cond(state0_prb.get_prev() == MXU_COMPUTE,
                 "get_prev must preserve MXU_COMPUTE prior to MXU_ERR_FAULT");
      check_cond(sub.items.size() == 3,
                 "subscriber must receive all 3 state transitions on ap");

      // 3. Packed struct wait_value
      target_hdr = '{id: 8'hA5, addr: 32'h8000_1000, len: 4'd7};
      fork
        begin
          repeat (2) @(posedge clk);
          t0_hdr <= target_hdr;
        end
      join_none
      hdr0_prb.wait_value(target_hdr, 32'd10);
      check_cond(!hdr0_prb.timed_out() && (hdr0_prb.get_value() == target_hdr),
                 "packed struct wait_value must match target_hdr");

      // 4. Warm mid-test reset re-arms baseline cleanly
      rst_n    <= 1'b0;
      t0_state <= MXU_IDLE;
      repeat (2) @(posedge clk);
      rst_n    <= 1'b1;
      repeat (2) @(posedge clk);
      check_cond(state0_prb.get_reset_count() == 64'd2,
                 "warm mid-test reset must increment reset_count to 2");

      // 5. Timeout diagnostic check on wait_value
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_UVM_PROBE";
      catcher.caught_cnt = 0;
      state0_prb.wait_value(MXU_DRAIN, 32'd3);
      check_cond(state0_prb.timed_out() && (catcher.caught_cnt == 1),
                 "wait_value timeout must set timed_out() and emit STD_UVM_PROBE error");
      catcher.arm = 1'b0;

      // 6. MAX_STUCK_CYCLES watchdog check
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_UVM_PROBE_STUCK";
      catcher.caught_cnt = 0;
      stuck_prb.set_enabled(1'b1);
      repeat (7) @(posedge clk);
      stuck_prb.set_enabled(1'b0);
      check_cond(catcher.caught_cnt == 1,
                 "MAX_STUCK_CYCLES=4 must fire STD_UVM_PROBE_STUCK once per dwell episode");
      catcher.arm = 1'b0;

      // 7. Registry EOT X-check and report table
      check_cond(std_uvm_probe_registry::check_no_x("*"),
                 "check_no_x must pass when zero X/Z samples occurred");
      std_uvm_probe_registry::report("*", UVM_LOW);

      phase.drop_objection(this, "std_uvm_probe verification complete");
    endtask : run_phase

    // Function: final_phase
    //
    // UVM `final_phase` hook.
    virtual function void final_phase(uvm_phase phase);
      uvm_report_server srv = uvm_report_server::get_server();
      super.final_phase(phase);
      if ((srv.get_severity_count(UVM_ERROR) == 0) &&
          (srv.get_severity_count(UVM_FATAL) == 0)) begin
        `uvm_info("STD_UVM_PROBE_TEST", "UVM TEST PASSED", UVM_NONE)
      end else begin
        `uvm_fatal("STD_UVM_PROBE_TEST", "UVM TEST FAILED")
      end
    endfunction : final_phase
  endclass : std_uvm_probe_test

  initial begin
    run_test();
  end
endmodule : tb_top
