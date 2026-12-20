//------------------------------------------------------------------------------
// File: test_std_credit_uvm.sv
// Project: std_credit
// Description: UVM verification suite for std_credit_pkg and std_credit_if.
//------------------------------------------------------------------------------

//----------------------------------------------------------------------------
// Module: tb_top
//
// std_credit unit testbench module `tb_top`.
//----------------------------------------------------------------------------
module tb_top;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  `include "uvm_macros.svh"
  import std_credit_pkg::*;

  logic       clk = 1'b0;
  logic       rst_n = 1'b0;
  logic       con_vld = 1'b0;
  logic [3:0] con_cnt = 4'd0;
  logic       ret_vld = 1'b0;
  logic [3:0] ret_cnt = 4'd0;
  logic       tx_req = 1'b0;

  always #5ns clk = ~clk;

  std_credit_if #(
    .MAX_CREDITS           (32'd8),
    .INIT_CREDITS          (32'd8),
    .DYNAMIC_INIT          (1'b0),
    .STEP_W                (32'd4),
    .MIN_RET_CYCLES        (32'd2),
    .MAX_STARVE_CYCLES     (32'd16),
    .CHECK_EXHAUST_WITNESS (1'b1)
  ) u_uvm_crd_if (
    .clk            (clk),
    .rst_n          (rst_n),
    .consume_vld    (con_vld),
    .consume_cnt    (con_cnt),
    .return_vld     (ret_vld),
    .return_cnt     (ret_cnt),
    .tx_req_pending (tx_req),
    .init_done      (1'b1)
  );

  //----------------------------------------------------------------------------
  // Class: expected_crd_err_catcher
  //
  // std_credit unit testbench reference class `expected_crd_err_catcher`.
  //----------------------------------------------------------------------------
  class expected_crd_err_catcher extends uvm_report_catcher;
    `uvm_object_utils(expected_crd_err_catcher)

    bit    arm        = 1'b0;
    string expect_sub = "";
    int    caught_cnt = 0;

    // Function: new
    //
    // Constructs `expected_crd_err_catcher`.
    function new(string name = "expected_crd_err_catcher");
      super.new(name);
    endfunction : new

    // Function: catch
    //
    // Executes `catch`.
    virtual function action_e catch();
      if (arm && (get_severity() == UVM_ERROR) && (get_id() == "STD_CREDIT")) begin
        string m;
        m = get_message();
        if ((expect_sub.len() == 0) || (uvm_is_match({"*", expect_sub, "*"}, m))) begin
          caught_cnt++;
          return CAUGHT;
        end
      end
      return THROW;
    endfunction : catch
  endclass : expected_crd_err_catcher

  //----------------------------------------------------------------------------
  // Class: std_credit_uvm_test
  //
  // std_credit unit testbench reference class `std_credit_uvm_test`.
  //----------------------------------------------------------------------------
  class std_credit_uvm_test extends uvm_test;
    `uvm_component_utils(std_credit_uvm_test)

    std_credit_monitor       crd_mon;
    std_credit_pool          main_pool;
    std_credit_pool          dyn_pool;
    std_credit_vc_pool       vc_pool;
    expected_crd_err_catcher err_catcher;

    // Function: new
    //
    // Constructs `std_credit_uvm_test`.
    function new(string name = "std_credit_uvm_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      int unsigned vc_ded[];
      super.build_phase(phase);

      crd_mon   = std_credit_monitor::type_id::create("crd_mon", this);
      main_pool = std_credit_pool::type_id::create("main_pool");
      dyn_pool  = std_credit_pool::type_id::create("dyn_pool");
      vc_pool   = std_credit_vc_pool::type_id::create("vc_pool");

      main_pool.configure(32'd8, 32'd8, 32'd3, 1'b0, 1'b0);
      dyn_pool.configure(32'd12, 32'd0, 32'd2, 1'b0, 1'b1);

      vc_ded = new[3];
      vc_ded[0] = 32'd4;
      vc_ded[1] = 32'd4;
      vc_ded[2] = 32'd2;
      vc_pool.configure_vc(32'd3, vc_ded, 32'd6, 32'd2, 1'b0);

      crd_mon.register_pool(main_pool, 1'b1);
      crd_mon.register_pool(dyn_pool, 1'b1);
      crd_mon.register_vc_pool(vc_pool, 1'b1);

      err_catcher = expected_crd_err_catcher::type_id::create("err_catcher");
      uvm_report_cb::add(null, err_catcher);
    endfunction : build_phase

    // Function: check_cond
    //
    // Executes `check_cond`.
    function void check_cond(bit cond, string msg);
      if (!cond) begin
        `uvm_fatal("STD_CREDIT_TEST", msg)
      end
    endfunction : check_cond

    // Function: verify_single_pool_negative
    //
    // Executes `verify_single_pool_negative`.
    function void verify_single_pool_negative();
      std_credit_pool neg_p;
      neg_p = std_credit_pool::type_id::create("neg_p");
      check_cond(neg_p.state() == STD_CRD_UNINIT, "neg_p initial state must be STD_CRD_UNINIT");
      neg_p.configure(32'd4, 32'd4, 32'd4, 1'b0, 1'b0);
      check_cond(neg_p.state() == STD_CRD_ACTIVE, "neg_p configured state must be STD_CRD_ACTIVE");

      err_catcher.arm        = 1'b1;
      err_catcher.expect_sub = "Credit underflow";
      err_catcher.caught_cnt = 0;
      check_cond(!neg_p.consume(32'd5, 64'd10), "consume(5) on avail=4 must fail");
      check_cond(err_catcher.caught_cnt == 1, "underflow error must be reported");

      err_catcher.expect_sub = "Credit overflow";
      err_catcher.caught_cnt = 0;
      check_cond(!neg_p.give_back(32'd1, 64'd11), "give_back(1) on in_use=0 must fail");
      check_cond(err_catcher.caught_cnt == 1, "overflow error must be reported");

      check_cond(neg_p.consume(32'd2, 64'd20), "consume(2) must succeed");
      err_catcher.expect_sub = "Premature credit return";
      err_catcher.caught_cnt = 0;
      check_cond(!neg_p.give_back(32'd2, 64'd22), "give_back at +2 (< min_ret_latency=4) must fail");
      check_cond(err_catcher.caught_cnt == 1, "premature return error must be reported");

      err_catcher.expect_sub = "Credit starvation";
      err_catcher.caught_cnt = 0;
      for (int c = 0; c < 6; c++) begin
        void'(neg_p.step_starvation(1'b1, 32'd4));
      end
      check_cond(err_catcher.caught_cnt == 1, "starvation beyond max_starve_cyc=4 must report once");
      check_cond(neg_p.starve_max_cycles() == 32'd6, "starve_max_cycles must track peak stall");

      err_catcher.expect_sub = "EOT credit vacuity";
      err_catcher.caught_cnt = 0;
      check_cond(!neg_p.check_eot(1'b1), "vacuous pool must fail check_eot(1)");
      check_cond(err_catcher.caught_cnt == 1, "vacuity error must be reported");

      neg_p.reset(32'd4, 1'b0);
      check_cond(neg_p.consume(32'd3, 64'd50), "consume(3) after reset must succeed");
      err_catcher.expect_sub = "EOT credit leak";
      err_catcher.caught_cnt = 0;
      check_cond(!neg_p.check_eot(1'b0), "leaked pool must fail check_eot(0)");
      check_cond(err_catcher.caught_cnt == 1, "EOT leak error must be reported");
      check_cond(neg_p.error_count() == 32'd6, "neg_p must accumulate all 6 protocol errors");

      err_catcher.arm = 1'b0;
    endfunction : verify_single_pool_negative

    // Function: verify_active_pools_and_vc
    //
    // Executes `verify_active_pools_and_vc`.
    function void verify_active_pools_and_vc();
      check_cond(dyn_pool.state() == STD_CRD_ADVERTISING,
                 "dyn_pool must start in STD_CRD_ADVERTISING");
      check_cond(dyn_pool.advertise(32'd6, 64'd1), "advertise(6) must succeed");
      check_cond(dyn_pool.advertise(32'd6, 64'd2), "second advertise(6) must reach max=12");
      check_cond(dyn_pool.state() == STD_CRD_ACTIVE,
                 "dyn_pool reaching max_credits must enter STD_CRD_ACTIVE");
      check_cond(dyn_pool.consume(32'd12, 64'd5), "dyn_pool consume(12) must exhaust pool");
      check_cond(!dyn_pool.try_consume(32'd1, 64'd6), "try_consume on exhausted pool must return 0");
      check_cond(dyn_pool.denied_count() == 64'd1, "denied_count must increment on failed try_consume");
      check_cond(dyn_pool.give_back(32'd12, 64'd8), "dyn_pool give_back(12) after min_lat=2 must pass");

      check_cond(main_pool.consume(32'd5, 64'd10), "main_pool pre-reset consume(5) must pass");
      main_pool.reset();
      check_cond((main_pool.avail() == 32'd8) && (main_pool.in_use() == 32'd0),
                 "main_pool warm reset must clear in-flight pipeline and restore 8 credits");
      check_cond(main_pool.consume(32'd8, 64'd20), "main_pool consume(8) must exhaust pool");
      check_cond(main_pool.exhausted_events() == 64'd1, "main_pool must record 1 exhausted event");
      check_cond(main_pool.give_back(32'd8, 64'd24), "main_pool give_back(8) at +4 must pass");

      check_cond(vc_pool.avail_vc(32'd0) == 32'd10, "VC0 initial avail must be ded(4)+shr(6)=10");
      check_cond(vc_pool.consume_vc(32'd0, 32'd7, 64'd10),
                 "VC0 consume(7) must take 4 dedicated + 3 shared");
      check_cond((vc_pool.vc_dedicated_avail(32'd0) == 32'd0) &&
                 (vc_pool.vc_shared_borrowed(32'd0) == 32'd3) &&
                 (vc_pool.shared_avail() == 32'd3),
                 "VC0 must borrow 3 shared credits after exhausting dedicated floor");
      check_cond(vc_pool.avail_vc(32'd1) == 32'd7,
                 "VC1 must retain its 4 dedicated credits plus 3 remaining shared credits");

      err_catcher.arm        = 1'b1;
      err_catcher.expect_sub = "VC1 illegal return";
      err_catcher.caught_cnt = 0;
      check_cond(!vc_pool.give_back_vc(32'd1, 32'd1, 64'd15),
                 "VC1 returning credit when VC1 holds 0 must fail even while VC0 holds 7");
      check_cond(err_catcher.caught_cnt == 1, "cross-VC illegal return must report STD_CREDIT error");
      err_catcher.arm = 1'b0;

      check_cond(vc_pool.consume_vc(32'd0, 32'd3, 64'd12),
                 "VC0 consume(3) must exhaust remaining shared credits (avail_vc(0)==0)");
      check_cond(vc_pool.avail_vc(32'd0) == 32'd0, "VC0 must reach 0 available credits");
      check_cond(vc_pool.avail_vc(32'd2) == 32'd2, "VC2 dedicated floor of 2 must remain intact");

      check_cond(vc_pool.give_back_vc(32'd0, 32'd4, 64'd16),
                 "VC0 returning 4 credits must restore borrowed shared credits first");
      check_cond((vc_pool.vc_shared_borrowed(32'd0) == 32'd2) &&
                 (vc_pool.shared_avail() == 32'd4) &&
                 (vc_pool.vc_dedicated_avail(32'd0) == 32'd0),
                 "shared pool must be restored before VC0 dedicated floor");

      check_cond(vc_pool.give_back_vc(32'd0, 32'd6, 64'd18),
                 "VC0 returning remaining 6 credits must restore full shared+dedicated balance");
      check_cond((vc_pool.vc_in_use(32'd0) == 32'd0) && (vc_pool.shared_avail() == 32'd6),
                 "VC0 and shared pool must be completely restored for clean check_phase");
    endfunction : verify_active_pools_and_vc

    // Task: run_phase
    //
    // UVM `run_phase` hook.
    virtual task run_phase(uvm_phase phase);
      phase.raise_objection(this, "std_credit_uvm_test stimulus");
      verify_single_pool_negative();
      verify_active_pools_and_vc();

      rst_n   <= 1'b0;
      con_vld <= 1'b0;
      ret_vld <= 1'b0;
      repeat (2) @(posedge clk);
      rst_n <= 1'b1;
      @(posedge clk);

      con_vld <= 1'b1;
      con_cnt <= 4'd8;
      tx_req  <= 1'b1;
      @(posedge clk);
      con_vld <= 1'b0;
      con_cnt <= 4'd0;
      tx_req  <= 1'b0;
      repeat (3) @(posedge clk);
      ret_vld <= 1'b1;
      ret_cnt <= 4'd8;
      @(posedge clk);
      ret_vld <= 1'b0;
      ret_cnt <= 4'd0;
      @(posedge clk);

      check_cond(u_uvm_crd_if.check_eot("uvm_pin_if"),
                 "std_credit_if in STD_CREDIT_UVM mode must pass check_eot");
      check_cond(u_uvm_crd_if.get_error_count() == 32'd0,
                 "std_credit_if in STD_CREDIT_UVM mode must have 0 errors");

      phase.drop_objection(this, "std_credit_uvm_test complete");
    endtask : run_phase

    // Function: final_phase
    //
    // UVM `final_phase` hook.
    virtual function void final_phase(uvm_phase phase);
      uvm_coreservice_t cs;
      uvm_report_server srv;
      super.final_phase(phase);
      cs  = uvm_coreservice_t::get();
      srv = cs.get_report_server();
      if ((srv.get_severity_count(UVM_ERROR) == 0) &&
          (srv.get_severity_count(UVM_FATAL) == 0) &&
          (main_pool.state() == STD_CRD_DRAINING) &&
          (vc_pool.vc_pool_state() == STD_CRD_DRAINING)) begin
        uvm_report_info("STD_CREDIT_TEST", "UVM TEST PASSED", UVM_LOW);
      end else begin
        `uvm_fatal("STD_CREDIT_TEST", "UVM TEST FAILED")
      end
    endfunction : final_phase
  endclass : std_credit_uvm_test

  initial begin
    run_test("std_credit_uvm_test");
  end

endmodule : tb_top
