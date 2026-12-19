//------------------------------------------------------------------------------
// File: test_std_tag.sv
// Description: Verilator + UVM 2020.3.1 verification suite for std_tag_pkg
//              (concurrent tag contention, blocking wakeup on free/reset,
//              alloc timeout, double-free, RTL OoO responder tracking, AXI
//              multi-ID FIFO mode, in-order violation, duplicate/phantom/
//              timeout/leak detection, and warm reset).
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

package std_tag_test_types_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  typedef struct packed {
    logic [31:0] addr;
    logic [3:0]  len;
    logic        fast_hit;
  } mem_req_t;

  typedef struct packed {
    logic [31:0] rdata;
    logic        err;
  } mem_rsp_t;
endpackage : std_tag_test_types_pkg

//----------------------------------------------------------------------------
// Module: rtl_ooo_responder
//
// std_tag unit testbench module `rtl_ooo_responder`.
//----------------------------------------------------------------------------
module rtl_ooo_responder (
  input  logic         clk,
  input  logic         rst_n,
  input  logic         req_vld,
  input  logic [2:0]   req_tag,
  input  logic [31:0]  req_addr,
  input  logic         req_fast,
  output logic         rsp_vld,
  output logic [2:0]   rsp_tag,
  output logic [31:0]  rsp_data
);
  timeunit 1ns;
  timeprecision 1ps;

  logic        vld_q[0:7];
  int unsigned rem_q[0:7];
  logic [31:0] data_q[0:7];

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      rsp_vld  <= 1'b0;
      rsp_tag  <= 3'd0;
      rsp_data <= 32'd0;
      for (int i = 0; i < 8; i++) begin
        vld_q[i]  <= 1'b0;
        rem_q[i]  <= 32'd0;
        data_q[i] <= 32'd0;
      end
    end else begin
      int fired_idx;
      fired_idx = -1;
      rsp_vld   <= 1'b0;

      for (int i = 0; i < 8; i++) begin
        if (vld_q[i]) begin
          if ((rem_q[i] <= 32'd1) && (fired_idx < 0)) begin
            fired_idx = i;
            vld_q[i]  <= 1'b0;
            rsp_vld   <= 1'b1;
            rsp_tag   <= 3'(i);
            rsp_data  <= data_q[i];
          end else if (rem_q[i] > 32'd1) begin
            rem_q[i] <= rem_q[i] - 32'd1;
          end
        end
      end

      if (req_vld) begin
        vld_q[req_tag]  <= 1'b1;
        rem_q[req_tag]  <= req_fast ? 32'd1 : 32'd5;
        data_q[req_tag] <= req_addr ^ 32'hA5A5_0000;
      end
    end
  end
endmodule : rtl_ooo_responder

//----------------------------------------------------------------------------
// Module: tb_top
//
// std_tag unit testbench module `tb_top`.
//----------------------------------------------------------------------------
module tb_top;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_tag_pkg::*;
  import std_tag_test_types_pkg::*;

  logic        clk      = 1'b0;
  logic        rst_n    = 1'b0;
  logic        req_vld  = 1'b0;
  logic [2:0]  req_tag  = 3'd0;
  logic [31:0] req_addr = 32'd0;
  logic        req_fast = 1'b0;
  logic        rsp_vld;
  logic [2:0]  rsp_tag;
  logic [31:0] rsp_data;
  longint unsigned g_cycle = 64'd0;

  always #5ns clk = ~clk;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      g_cycle <= 64'd0;
    end else begin
      g_cycle <= g_cycle + 64'd1;
    end
  end

  rtl_ooo_responder u_dut (
    .clk      (clk),
    .rst_n    (rst_n),
    .req_vld  (req_vld),
    .req_tag  (req_tag),
    .req_addr (req_addr),
    .req_fast (req_fast),
    .rsp_vld  (rsp_vld),
    .rsp_tag  (rsp_tag),
    .rsp_data (rsp_data)
  );

  //----------------------------------------------------------------------------
  // Class: tag_err_catcher
  //
  // std_tag unit testbench reference class `tag_err_catcher`.
  //----------------------------------------------------------------------------
  class tag_err_catcher extends uvm_report_catcher;
    `uvm_object_utils(tag_err_catcher)

    bit    arm        = 1'b0;
    string expect_id  = "";
    int    caught_cnt = 0;

    // Function: new
    //
    // Constructs `tag_err_catcher`.
    function new(string name = "tag_err_catcher");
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
  endclass : tag_err_catcher

  //----------------------------------------------------------------------------
  // Class: std_tag_test
  //
  // std_tag unit testbench reference class `std_tag_test`.
  //----------------------------------------------------------------------------
  class std_tag_test extends uvm_test;
    `uvm_component_utils(std_tag_test)

    std_tag_pool #(32'd3)                pool;
    std_rob_tracker #(mem_req_t, mem_rsp_t) rob;
    tag_err_catcher                      catcher;

    // Function: new
    //
    // Constructs `std_tag_test`.
    function new(string name = "std_tag_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction : new

    // Function: check_cond
    //
    // Executes `check_cond`.
    function void check_cond(bit cond, string msg);
      if (!cond) begin
        `uvm_fatal("STD_TAG_TEST", msg)
      end
    endfunction : check_cond

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      pool    = std_tag_pool#(32'd3)::type_id::create("pool");
      rob     = std_rob_tracker#(mem_req_t, mem_rsp_t)::type_id::create("rob");
      catcher = tag_err_catcher::type_id::create("catcher");
      uvm_report_cb::add(null, catcher);
    endfunction : build_phase

    // Task: verify_pool_contention_and_wakeup
    //
    // Executes `verify_pool_contention_and_wakeup`.
    task verify_pool_contention_and_wakeup();
      std_tag_id_t held[0:3], denied_t, woke_tags[0:2];
      time         woke_times[0:2], free_times[0:2];
      pool.configure(32'd4);
      for (int i = 0; i < 4; i++) begin
        check_cond(pool.try_alloc(held[i]), "initial 4 try_alloc calls must succeed");
      end
      check_cond(!pool.try_alloc(denied_t) && (denied_t == STD_TAG_INVALID), "5th denied");
      check_cond((pool.active_count() == 32'd4) && (pool.available_count() == 32'd0), "full");
      fork
        begin pool.alloc(woke_tags[0]); woke_times[0] = $time; end
        begin pool.alloc(woke_tags[1]); woke_times[1] = $time; end
        begin pool.alloc(woke_tags[2]); woke_times[2] = $time; end
        begin
          for (int k = 0; k < 3; k++) begin
            repeat (2) @(posedge clk);
            free_times[k] = $time;
            pool.free(held[k]);
          end
        end
      join
      for (int k = 0; k < 3; k++) begin
        check_cond(woke_times[k] == free_times[k], "alloc must wake in same slot as free()");
        check_cond(pool.is_active(woke_tags[k]), "woken tag must be marked active");
      end
    endtask : verify_pool_contention_and_wakeup

    // Task: verify_pool_timeout_free_and_reset
    //
    // Executes `verify_pool_timeout_free_and_reset`.
    task verify_pool_timeout_free_and_reset();
      std_tag_id_t to_tag;
      std_tag_id_t rst_tag;
      time         rst_time;
      time         wake_time;

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_TAG_ALLOC_TIMEOUT";
      catcher.caught_cnt = 0;
      pool.alloc(to_tag, 32'd15);
      check_cond(pool.timed_out() && (to_tag == STD_TAG_INVALID) && (catcher.caught_cnt == 1),
                 "bounded alloc must time out and report STD_TAG_ALLOC_TIMEOUT");
      catcher.arm = 1'b0;

      fork
        begin
          pool.alloc(rst_tag);
          wake_time = $time;
        end
        begin
          repeat (2) @(posedge clk);
          rst_time = $time;
          pool.reset();
        end
      join
      check_cond((wake_time == rst_time) && (rst_tag == 32'd0),
                 "warm reset() must wake blocked alloc() immediately");
      pool.free(rst_tag);

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_TAG_FREE";
      catcher.caught_cnt = 0;
      pool.free(rst_tag);
      pool.free(32'd99);
      check_cond(catcher.caught_cnt == 2,
                 "double-free and out-of-range free must report STD_TAG_FREE");
      catcher.arm = 1'b0;
      pool.configure(32'd8);
    endtask : verify_pool_timeout_free_and_reset

    // Task: drive_rtl_req
    //
    // Executes `drive_rtl_req`.
    task drive_rtl_req(std_tag_id_t tag, mem_req_t req);
      @(posedge clk);
      req_vld  <= 1'b1;
      req_tag  <= tag[2:0];
      req_addr <= req.addr;
      req_fast <= req.fast_hit;
      check_cond(rob.issue(tag, req, g_cycle + 64'd1), "issue RTL req into ROB");
    endtask : drive_rtl_req

    // Task: verify_rtl_ooo_rob
    //
    // Executes `verify_rtl_ooo_rob`.
    task verify_rtl_ooo_rob();
      std_tag_id_t t_slow, t_fast;
      mem_req_t    s_req, f_req;
      int          retired_cnt = 0;
      rob.configure(STD_TAG_OOO, 1'b0, 32'd8);
      pool.alloc(t_slow);
      pool.alloc(t_fast);
      s_req = '{addr: 32'h1000_0010, len: 4'd3, fast_hit: 1'b0};
      f_req = '{addr: 32'h2000_0020, len: 4'd1, fast_hit: 1'b1};
      drive_rtl_req(t_slow, s_req);
      drive_rtl_req(t_fast, f_req);
      @(posedge clk);
      req_vld <= 1'b0;

      repeat (10) begin
        @(posedge clk);
        if (rsp_vld) begin
          mem_rsp_t        rsp_item = '{rdata: rsp_data, err: 1'b0};
          mem_req_t        matched;
          longint unsigned lat;
          check_cond(rob.complete(std_tag_id_t'(rsp_tag), rsp_item, g_cycle, matched, lat),
                     "OoO RTL completion must match ROB entry");
          check_cond(rsp_item.rdata == (matched.addr ^ 32'hA5A5_0000), "OoO rdata match");
          pool.free(std_tag_id_t'(rsp_tag));
          retired_cnt++;
        end
      end
      check_cond((retired_cnt == 2) && rob.check_quiescent() && (rob.max_latency() == 64'd6),
                 "both RTL OoO responses must retire cleanly with max_latency=6");
    endtask : verify_rtl_ooo_rob

    // Function: verify_multi_id_fifo_mode
    //
    // Executes `verify_multi_id_fifo_mode`.
    function void verify_multi_id_fifo_mode();
      mem_req_t        r0, r1, r2, matched;
      mem_rsp_t        rsp_v;
      longint unsigned lat;

      rob.configure(STD_TAG_OOO, 1'b1, 32'd8);
      r0    = '{addr: 32'hA000_0000, len: 4'd0, fast_hit: 1'b1};
      r1    = '{addr: 32'hA000_0004, len: 4'd1, fast_hit: 1'b1};
      r2    = '{addr: 32'hB000_0008, len: 4'd2, fast_hit: 1'b0};
      rsp_v = '{rdata: 32'h0, err: 1'b0};

      check_cond(rob.issue(32'd2, r0, 64'd10), "first issue on tag 2");
      check_cond(rob.issue(32'd1, r2, 64'd11), "interleaved issue on tag 1");
      check_cond(rob.issue(32'd2, r1, 64'd14), "second FIFO issue on tag 2");

      check_cond(rob.complete(32'd2, rsp_v, 64'd18, matched, lat) &&
                 (matched == r0) && (lat == 64'd8),
                 "first completion on tag 2 must match oldest r0 with latency 8");
      check_cond(rob.complete(32'd1, rsp_v, 64'd19, matched, lat) &&
                 (matched == r2) && (lat == 64'd8),
                 "interleaved completion on tag 1 must match r2");
      check_cond(rob.complete(32'd2, rsp_v, 64'd20, matched, lat) &&
                 (matched == r1) && (lat == 64'd6),
                 "second completion on tag 2 must match r1 with latency 6");
      check_cond(rob.check_quiescent(), "multi-ID ROB must drain to quiescent");
    endfunction : verify_multi_id_fifo_mode

    // Function: verify_rob_negative_and_reset
    //
    // Executes `verify_rob_negative_and_reset`.
    function void verify_rob_negative_and_reset();
      mem_req_t        req_a, req_b, matched;
      mem_rsp_t        rsp_v;
      longint unsigned lat;

      req_a = '{addr: 32'h1111_0000, len: 4'd0, fast_hit: 1'b0};
      req_b = '{addr: 32'h2222_0000, len: 4'd1, fast_hit: 1'b0};
      rsp_v = '{rdata: 32'hCAFE_BABE, err: 1'b0};

      rob.configure(STD_TAG_IN_ORDER, 1'b0, 32'd8);
      check_cond(rob.issue(32'd0, req_a, 64'd100), "issue tag 0");
      check_cond(rob.issue(32'd1, req_b, 64'd102), "issue tag 1");

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_TAG_DUP_ISSUE";
      catcher.caught_cnt = 0;
      check_cond(!rob.issue(32'd0, req_b, 64'd103) && (catcher.caught_cnt == 1),
                 "duplicate active tag must report STD_TAG_DUP_ISSUE");

      catcher.expect_id  = "STD_TAG_PHANTOM";
      catcher.caught_cnt = 0;
      check_cond(!rob.complete(32'd5, rsp_v, 64'd104, matched, lat) &&
                 (catcher.caught_cnt == 1),
                 "idle tag completion must report STD_TAG_PHANTOM");

      catcher.expect_id  = "STD_TAG_ORDER";
      catcher.caught_cnt = 0;
      check_cond(!rob.complete(32'd1, rsp_v, 64'd105, matched, lat) &&
                 (catcher.caught_cnt == 1),
                 "out-of-order retirement in STD_TAG_IN_ORDER must report STD_TAG_ORDER");

      catcher.expect_id  = "STD_TAG_TIMEOUT";
      catcher.caught_cnt = 0;
      check_cond(!rob.check_timeouts(64'd120, 64'd10) && (catcher.caught_cnt == 1),
                 "stalled tag 0 must report STD_TAG_TIMEOUT");

      catcher.expect_id  = "STD_TAG_LEAK";
      catcher.caught_cnt = 0;
      check_cond(!rob.check_quiescent() && (catcher.caught_cnt == 1),
                 "unretired tag 0 must report STD_TAG_LEAK");
      catcher.arm = 1'b0;

      rob.reset();
      check_cond((rob.in_flight_count() == 32'd0) && rob.check_quiescent(),
                 "warm rob.reset() must clear leaked entries cleanly");
      rob.report(UVM_LOW);
    endfunction : verify_rob_negative_and_reset

    // Task: run_phase
    //
    // UVM `run_phase` hook.
    virtual task run_phase(uvm_phase phase);
      phase.raise_objection(this, "std_tag verification");
      rst_n <= 1'b0;
      repeat (2) @(posedge clk);
      rst_n <= 1'b1;
      @(posedge clk);

      verify_pool_contention_and_wakeup();
      verify_pool_timeout_free_and_reset();
      verify_rtl_ooo_rob();
      verify_multi_id_fifo_mode();
      verify_rob_negative_and_reset();

      phase.drop_objection(this, "std_tag verification complete");
    endtask : run_phase

    // Function: final_phase
    //
    // UVM `final_phase` hook.
    virtual function void final_phase(uvm_phase phase);
      uvm_report_server srv = uvm_report_server::get_server();
      super.final_phase(phase);
      if ((srv.get_severity_count(UVM_ERROR) == 0) &&
          (srv.get_severity_count(UVM_FATAL) == 0)) begin
        `uvm_info("STD_TAG_TEST", "UVM TEST PASSED", UVM_NONE)
      end else begin
        `uvm_fatal("STD_TAG_TEST", "UVM TEST FAILED")
      end
    endfunction : final_phase
  endclass : std_tag_test

  initial begin
    run_test();
  end
endmodule : tb_top
