//------------------------------------------------------------------------------
// File: test_std_credit_if.sv
// Project: std_credit
// Description: Standalone RTL, warm-reset, dynamic-init, and 5-mutant harness.
//------------------------------------------------------------------------------

//----------------------------------------------------------------------------
// Module: credit_link_dut
//
// std_credit unit testbench module `credit_link_dut`.
//----------------------------------------------------------------------------
module credit_link_dut #(
  parameter int unsigned MAX_CREDITS = 32'd8,
  parameter int unsigned STEP_W      = 32'd4,
  parameter int unsigned RET_LAT     = 32'd4
) (
  input  logic              clk,
  input  logic              rst_n,
  input  logic              enable_traffic,
  input  int unsigned       mutant_mode,
  output logic              consume_vld,
  output logic [STEP_W-1:0] consume_cnt,
  output logic              return_vld,
  output logic [STEP_W-1:0] return_cnt,
  output logic              tx_req_pending
);
  timeunit 1ns;
  timeprecision 1ps;

  localparam int unsigned MUT_NONE         = 32'd0;
  localparam int unsigned MUT_UNDERFLOW    = 32'd1;
  localparam int unsigned MUT_OVERFLOW     = 32'd2;
  localparam int unsigned MUT_EARLY_RETURN = 32'd3;
  localparam int unsigned MUT_STARVATION   = 32'd4;
  localparam int unsigned MUT_LEAK_AT_EOT  = 32'd5;

  int unsigned tx_avail;
  int unsigned sent_pkts;
  int unsigned pipe_cnt [0:RET_LAT];
  bit          injected_once;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      tx_avail      <= MAX_CREDITS;
      sent_pkts     <= 32'd0;
      consume_vld   <= 1'b0;
      consume_cnt   <= '0;
      return_vld    <= 1'b0;
      return_cnt    <= '0;
      tx_req_pending <= 1'b0;
      injected_once <= 1'b0;
      for (int i = 0; i <= RET_LAT; i++) begin
        pipe_cnt[i] <= 32'd0;
      end
    end else begin
      int unsigned next_con;
      int unsigned due_ret;
      next_con = 32'd0;
      due_ret  = pipe_cnt[RET_LAT - 1];

      if ((mutant_mode == MUT_STARVATION) ||
          ((mutant_mode == MUT_LEAK_AT_EOT) && (sent_pkts == 32'd12)) ||
          ((mutant_mode == MUT_UNDERFLOW) && (!injected_once) && (tx_avail == 32'd0))) begin
        due_ret = 32'd0;
      end

      if ((mutant_mode == MUT_OVERFLOW) && (!injected_once) && (sent_pkts == 32'd0)) begin
        due_ret       = 32'd1;
        injected_once <= 1'b1;
      end

      if ((mutant_mode == MUT_EARLY_RETURN) && (!injected_once) && (pipe_cnt[0] > 32'd0)) begin
        due_ret       = due_ret + pipe_cnt[0];
        injected_once <= 1'b1;
      end

      if (enable_traffic && (sent_pkts < 32'd12)) begin
        tx_req_pending <= 1'b1;
        if (tx_avail >= 32'd2) begin
          next_con = 32'd2;
        end else if (tx_avail == 32'd1) begin
          next_con = 32'd1;
        end else if ((mutant_mode == MUT_UNDERFLOW) && (!injected_once)) begin
          next_con      = 32'd1;
          injected_once <= 1'b1;
        end
      end else begin
        tx_req_pending <= 1'b0;
      end

      consume_vld <= (next_con > 32'd0);
      consume_cnt <= STEP_W'(next_con);
      return_vld  <= (due_ret > 32'd0);
      return_cnt  <= STEP_W'(due_ret);

      if (next_con <= (tx_avail + due_ret)) begin
        tx_avail <= tx_avail - next_con + due_ret;
      end
      if (next_con > 32'd0) begin
        sent_pkts <= sent_pkts + 32'd1;
      end

      for (int i = RET_LAT; i >= 1; i--) begin
        if ((i == 1) && (mutant_mode == MUT_EARLY_RETURN) && (!injected_once) && (pipe_cnt[0] > 32'd0)) begin
          pipe_cnt[1] <= 32'd0;
        end else begin
          pipe_cnt[i] <= pipe_cnt[i - 1];
        end
      end
      pipe_cnt[0] <= next_con;
    end
  end
endmodule : credit_link_dut

//----------------------------------------------------------------------------
// Module: test_std_credit_if
//
// std_credit unit testbench module `test_std_credit_if`.
//----------------------------------------------------------------------------
module test_std_credit_if;
  timeunit 1ns;
  timeprecision 1ps;

  localparam int unsigned STEP_W = 32'd4;

  logic              clk = 1'b0;
  logic              dut_rst_n = 1'b0;
  logic              enable_traffic = 1'b0;
  int unsigned       mutant_mode = 32'd0;
  logic              dut_con_vld;
  logic [STEP_W-1:0] dut_con_cnt;
  logic              dut_ret_vld;
  logic [STEP_W-1:0] dut_ret_cnt;
  logic              dut_tx_pending;

  logic              dyn_rst_n = 1'b0;
  logic              dyn_con_vld = 1'b0;
  logic [STEP_W-1:0] dyn_con_cnt = '0;
  logic              dyn_ret_vld = 1'b0;
  logic [STEP_W-1:0] dyn_ret_cnt = '0;
  logic              dyn_tx_pending = 1'b0;
  logic              dyn_init_done = 1'b0;

  always #5ns clk = ~clk;

  credit_link_dut #(
    .MAX_CREDITS (32'd8),
    .STEP_W      (STEP_W),
    .RET_LAT     (32'd4)
  ) u_dut (
    .clk            (clk),
    .rst_n          (dut_rst_n),
    .enable_traffic (enable_traffic),
    .mutant_mode    (mutant_mode),
    .consume_vld    (dut_con_vld),
    .consume_cnt    (dut_con_cnt),
    .return_vld     (dut_ret_vld),
    .return_cnt     (dut_ret_cnt),
    .tx_req_pending (dut_tx_pending)
  );

  std_credit_if #(
    .MAX_CREDITS           (32'd8),
    .INIT_CREDITS          (32'd8),
    .DYNAMIC_INIT          (1'b0),
    .STEP_W                (STEP_W),
    .MIN_RET_CYCLES        (32'd4),
    .MAX_STARVE_CYCLES     (32'd8),
    .CHECK_EXHAUST_WITNESS (1'b1)
  ) u_static_if (
    .clk            (clk),
    .rst_n          (dut_rst_n),
    .consume_vld    (dut_con_vld),
    .consume_cnt    (dut_con_cnt),
    .return_vld     (dut_ret_vld),
    .return_cnt     (dut_ret_cnt),
    .tx_req_pending (dut_tx_pending),
    .init_done      (1'b1)
  );

  std_credit_if #(
    .MAX_CREDITS           (32'd16),
    .INIT_CREDITS          (32'd0),
    .DYNAMIC_INIT          (1'b1),
    .STEP_W                (STEP_W),
    .MIN_RET_CYCLES        (32'd3),
    .MAX_STARVE_CYCLES     (32'd12),
    .CHECK_EXHAUST_WITNESS (1'b1)
  ) u_dyn_if (
    .clk            (clk),
    .rst_n          (dyn_rst_n),
    .consume_vld    (dyn_con_vld),
    .consume_cnt    (dyn_con_cnt),
    .return_vld     (dyn_ret_vld),
    .return_cnt     (dyn_ret_cnt),
    .tx_req_pending (dyn_tx_pending),
    .init_done      (dyn_init_done)
  );

  // Task: fail_now
  //
  // Executes `fail_now`.
  task automatic fail_now(input string reason);
    $display("TEST FAILED: %s", reason);
    $fatal(1, "%s", reason);
  endtask : fail_now

  // Task: reset_dut
  //
  // Executes `reset_dut`.
  task automatic reset_dut(input int unsigned cycles);
    dut_rst_n      <= 1'b0;
    enable_traffic <= 1'b0;
    repeat (cycles) @(posedge clk);
    dut_rst_n <= 1'b1;
    @(posedge clk);
  endtask : reset_dut

  // Task: run_clean
  //
  // Executes `run_clean`.
  task automatic run_clean();
    bit eot_ok;
    mutant_mode = 32'd0;
    reset_dut(32'd3);
    enable_traffic <= 1'b1;
    repeat (28) @(posedge clk);
    enable_traffic <= 1'b0;
    repeat (8) @(posedge clk);

    eot_ok = u_static_if.check_eot("clean");
    if (!eot_ok) begin
      fail_now("clean link failed check_eot");
    end
    if (u_static_if.get_error_count() != 32'd0) begin
      fail_now($sformatf("clean link reported %0d errors", u_static_if.get_error_count()));
    end
    if (u_static_if.get_min_avail() != 32'd0) begin
      fail_now($sformatf("clean link did not hit exhaustion witness: min_avail=%0d",
                         u_static_if.get_min_avail()));
    end
    if (u_static_if.get_avail() != 32'd8) begin
      fail_now($sformatf("clean link final avail=%0d expected 8", u_static_if.get_avail()));
    end
    if (u_static_if.get_total_consumed() == 64'd0) begin
      fail_now("clean link consumed zero credits");
    end
    $display("TEST clean PASSED (consumed=%0d, min_avail=%0d)",
             u_static_if.get_total_consumed(), u_static_if.get_min_avail());
  endtask : run_clean

  // Task: run_warm_reset
  //
  // Executes `run_warm_reset`.
  task automatic run_warm_reset();
    bit eot_ok;
    mutant_mode = 32'd0;
    reset_dut(32'd2);
    enable_traffic <= 1'b1;
    repeat (3) @(posedge clk);
    if (u_static_if.get_in_use() == 32'd0) begin
      fail_now("warm_reset setup had zero in-flight credits prior to mid-test reset");
    end

    dut_rst_n      <= 1'b0;
    enable_traffic <= 1'b0;
    repeat (3) @(posedge clk);
    if (u_static_if.get_avail() != 32'd8 || u_static_if.get_in_use() != 32'd0) begin
      fail_now("warm_reset did not restore avail=8, in_use=0 during !rst_n");
    end
    dut_rst_n <= 1'b1;
    @(posedge clk);

    if (u_static_if.get_reset_count() != 32'd2) begin
      fail_now($sformatf("warm_reset expected reset_count=2, got %0d",
                         u_static_if.get_reset_count()));
    end

    enable_traffic <= 1'b1;
    repeat (26) @(posedge clk);
    enable_traffic <= 1'b0;
    repeat (8) @(posedge clk);

    eot_ok = u_static_if.check_eot("warm_reset");
    if (!eot_ok || (u_static_if.get_error_count() != 32'd0)) begin
      fail_now($sformatf("warm_reset failed post-reset drain: err=%0d",
                         u_static_if.get_error_count()));
    end
    $display("TEST warm_reset PASSED (reset_count=%0d, consumed=%0d)",
             u_static_if.get_reset_count(), u_static_if.get_total_consumed());
  endtask : run_warm_reset

  // Task: run_dynamic_init
  //
  // Executes `run_dynamic_init`.
  task automatic run_dynamic_init();
    bit eot_ok;
    dyn_rst_n      <= 1'b0;
    dyn_init_done  <= 1'b0;
    dyn_con_vld    <= 1'b0;
    dyn_ret_vld    <= 1'b0;
    dyn_tx_pending <= 1'b0;
    repeat (2) @(posedge clk);
    dyn_rst_n <= 1'b1;
    @(posedge clk);

    if (u_dyn_if.get_avail() != 32'd0) begin
      fail_now("dynamic_init avail did not start at 0 after reset");
    end

    for (int i = 0; i < 4; i++) begin
      dyn_ret_vld <= 1'b1;
      dyn_ret_cnt <= 4'd4;
      @(posedge clk);
    end
    dyn_ret_vld   <= 1'b0;
    dyn_ret_cnt   <= 4'd0;
    dyn_init_done <= 1'b1;
    @(posedge clk);

    if (u_dyn_if.get_avail() != 32'd16) begin
      fail_now($sformatf("dynamic_init expected 16 advertised credits, got %0d",
                         u_dyn_if.get_avail()));
    end

    for (int i = 0; i < 4; i++) begin
      dyn_tx_pending <= 1'b1;
      dyn_con_vld    <= 1'b1;
      dyn_con_cnt    <= 4'd4;
      @(posedge clk);
    end
    dyn_tx_pending <= 1'b0;
    dyn_con_vld    <= 1'b0;
    dyn_con_cnt    <= 4'd0;
    repeat (4) @(posedge clk);

    for (int i = 0; i < 4; i++) begin
      dyn_ret_vld <= 1'b1;
      dyn_ret_cnt <= 4'd4;
      @(posedge clk);
    end
    dyn_ret_vld <= 1'b0;
    dyn_ret_cnt <= 4'd0;
    @(posedge clk);

    eot_ok = u_dyn_if.check_eot("dynamic_init");
    if (!eot_ok || (u_dyn_if.get_error_count() != 32'd0)) begin
      fail_now($sformatf("dynamic_init failed with err=%0d", u_dyn_if.get_error_count()));
    end
    if (u_dyn_if.get_min_avail() != 32'd0) begin
      fail_now("dynamic_init did not record min_avail=0");
    end
    $display("TEST dynamic_init PASSED (avail=%0d, consumed=%0d)",
             u_dyn_if.get_avail(), u_dyn_if.get_total_consumed());
  endtask : run_dynamic_init

  // Task: run_mutant
  //
  // Executes `run_mutant`.
  task automatic run_mutant(input string name, input int unsigned mode, input bit check_eot_leak);
    bit eot_ok;
    mutant_mode = mode;
    reset_dut(32'd2);
    enable_traffic <= 1'b1;
    repeat (24) @(posedge clk);
    enable_traffic <= 1'b0;
    repeat (8) @(posedge clk);

    if (check_eot_leak) begin
      eot_ok = u_static_if.check_eot(name);
      if (eot_ok) begin
        fail_now({name, ": check_eot unexpectedly passed on leaked credits"});
      end
    end
    if (u_static_if.get_error_count() == 32'd0) begin
      fail_now({name, ": std_credit_if failed to catch mutant (error_count == 0)"});
    end
    $display("MUTANT %s CAUGHT (error_count=%0d)", name, u_static_if.get_error_count());
  endtask : run_mutant

  initial begin
    string case_name;
    if (!$value$plusargs("CASE=%s", case_name)) begin
      case_name = "clean";
    end

    if (case_name == "clean") begin
      run_clean();
    end else if (case_name == "warm_reset") begin
      run_warm_reset();
    end else if (case_name == "dynamic_init") begin
      run_dynamic_init();
    end else if (case_name == "mut_underflow") begin
      run_mutant("mut_underflow", 32'd1, 1'b0);
    end else if (case_name == "mut_overflow") begin
      run_mutant("mut_overflow", 32'd2, 1'b0);
    end else if (case_name == "mut_early_return") begin
      run_mutant("mut_early_return", 32'd3, 1'b0);
    end else if (case_name == "mut_starvation") begin
      run_mutant("mut_starvation", 32'd4, 1'b0);
    end else if (case_name == "mut_leak_at_eot") begin
      run_mutant("mut_leak_at_eot", 32'd5, 1'b1);
    end else begin
      fail_now({"unknown +CASE=", case_name});
    end
    $finish;
  end

endmodule : test_std_credit_if
