//------------------------------------------------------------------------------
// File: test_std_arb.sv
// Description: Verilator + UVM 2020.3.1 verification suite for std_arb_pkg and
//              std_arb_if across RTL round-robin, weighted round-robin,
//              strict-priority/starving, and protocol-faulty arbiters.
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//----------------------------------------------------------------------------
// Module: rtl_rr_arb
//
// std_arb unit testbench module `rtl_rr_arb`.
//----------------------------------------------------------------------------
module rtl_rr_arb #(
  parameter int unsigned N = 32'd4
) (
  input  logic         clk,
  input  logic         rst_n,
  input  logic [N-1:0] req,
  input  logic         ready,
  output logic [N-1:0] gnt
);
  timeunit 1ns;
  timeprecision 1ps;

  int unsigned rr_ptr_q;
  int          win_comb;

  always_comb begin
    gnt      = '0;
    win_comb = -1;
    for (int unsigned k = 32'd0; k < N; k++) begin
      int unsigned idx;
      idx = (rr_ptr_q + k) % N;
      if (req[idx] === 1'b1) begin
        win_comb = int'(idx);
        break;
      end
    end
    if (win_comb >= 0) begin
      gnt[win_comb] = 1'b1;
    end
  end

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      rr_ptr_q <= 32'd0;
    end else if ((win_comb >= 0) && ready) begin
      rr_ptr_q <= ($unsigned(win_comb) + 32'd1) % N;
    end
  end
endmodule : rtl_rr_arb

//----------------------------------------------------------------------------
// Module: rtl_wrr_arb
//
// std_arb unit testbench module `rtl_wrr_arb`.
//----------------------------------------------------------------------------
module rtl_wrr_arb #(
  parameter int unsigned N  = 32'd4,
  parameter int unsigned W0 = 32'd4,
  parameter int unsigned W1 = 32'd2,
  parameter int unsigned W2 = 32'd1,
  parameter int unsigned W3 = 32'd1
) (
  input  logic         clk,
  input  logic         rst_n,
  input  logic [N-1:0] req,
  input  logic         ready,
  output logic [N-1:0] gnt
);
  timeunit 1ns;
  timeprecision 1ps;

  int unsigned weights[0:3];
  int unsigned quota_q[0:N-1];
  int unsigned rr_ptr_q;
  int          win_comb;
  bit          repl_comb;

  assign weights[0] = W0;
  assign weights[1] = W1;
  assign weights[2] = W2;
  assign weights[3] = W3;

  always_comb begin
    gnt       = '0;
    win_comb  = -1;
    repl_comb = 1'b0;
    if (req != '0) begin
      for (int unsigned k = 32'd0; k < N; k++) begin
        int unsigned idx;
        idx = (rr_ptr_q + k) % N;
        if ((req[idx] === 1'b1) && (quota_q[idx] > 32'd0)) begin
          win_comb = int'(idx);
          break;
        end
      end
      if (win_comb < 0) begin
        repl_comb = 1'b1;
        for (int unsigned k = 32'd0; k < N; k++) begin
          int unsigned idx;
          idx = (rr_ptr_q + k) % N;
          if ((req[idx] === 1'b1) && (weights[idx] > 32'd0)) begin
            win_comb = int'(idx);
            break;
          end
        end
      end
    end
    if (win_comb >= 0) begin
      gnt[win_comb] = 1'b1;
    end
  end

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      rr_ptr_q <= 32'd0;
      for (int unsigned i = 32'd0; i < N; i++) begin
        quota_q[i] <= weights[i];
      end
    end else if ((win_comb >= 0) && ready) begin
      int unsigned u_win;
      u_win = $unsigned(win_comb);
      for (int unsigned i = 32'd0; i < N; i++) begin
        int unsigned base_q;
        base_q     = repl_comb ? weights[i] : quota_q[i];
        quota_q[i] <= (i == u_win) ? (base_q - 32'd1) : base_q;
      end
      rr_ptr_q <= (u_win + 32'd1) % N;
    end
  end
endmodule : rtl_wrr_arb

//----------------------------------------------------------------------------
// Module: rtl_sp_arb
//
// std_arb unit testbench module `rtl_sp_arb`.
//----------------------------------------------------------------------------
module rtl_sp_arb #(
  parameter int unsigned N = 32'd4
) (
  input  logic [N-1:0] req,
  output logic [N-1:0] gnt
);
  timeunit 1ns;
  timeprecision 1ps;

  always_comb begin
    gnt = '0;
    for (int unsigned i = 32'd0; i < N; i++) begin
      if (req[i] === 1'b1) begin
        gnt[i] = 1'b1;
        break;
      end
    end
  end
endmodule : rtl_sp_arb

//----------------------------------------------------------------------------
// Module: tb_top
//
// std_arb unit testbench module `tb_top`.
//----------------------------------------------------------------------------
module tb_top;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_arb_pkg::*;

  logic       clk        = 1'b0;
  logic       rst_n      = 1'b0;
  logic [3:0] rr_req     = 4'b0000;
  logic       rr_ready   = 1'b1;
  logic [3:0] rr_gnt;
  logic [3:0] wrr_req    = 4'b0000;
  logic       wrr_ready  = 1'b1;
  logic [3:0] wrr_gnt;
  logic [3:0] sp_req     = 4'b0000;
  logic       sp_ready   = 1'b1;
  logic [3:0] sp_gnt;
  logic [3:0] flt_req    = 4'b0000;
  logic [3:0] flt_gnt    = 4'b0000;
  logic       flt_ready  = 1'b1;

  always #5ns clk = ~clk;

  rtl_rr_arb #(.N(32'd4)) u_rr (
    .clk   (clk),
    .rst_n (rst_n),
    .req   (rr_req),
    .ready (rr_ready),
    .gnt   (rr_gnt)
  );

  rtl_wrr_arb #(.N(32'd4)) u_wrr (
    .clk   (clk),
    .rst_n (rst_n),
    .req   (wrr_req),
    .ready (wrr_ready),
    .gnt   (wrr_gnt)
  );

  rtl_sp_arb #(.N(32'd4)) u_sp (
    .req (sp_req),
    .gnt (sp_gnt)
  );

  std_arb_if #(.N(32'd4)) u_rr_if  (.clk(clk), .rst_n(rst_n));
  std_arb_if #(.N(32'd4)) u_wrr_if (.clk(clk), .rst_n(rst_n));
  std_arb_if #(.N(32'd4)) u_sp_if  (.clk(clk), .rst_n(rst_n));
  std_arb_if #(.N(32'd4)) u_flt_if (.clk(clk), .rst_n(rst_n));

  assign u_rr_if.req    = rr_req;
  assign u_rr_if.gnt    = rr_gnt;
  assign u_rr_if.ready  = rr_ready;

  assign u_wrr_if.req   = wrr_req;
  assign u_wrr_if.gnt   = wrr_gnt;
  assign u_wrr_if.ready = wrr_ready;

  assign u_sp_if.req    = sp_req;
  assign u_sp_if.gnt    = sp_gnt;
  assign u_sp_if.ready  = sp_ready;

  assign u_flt_if.req   = flt_req;
  assign u_flt_if.gnt   = flt_gnt;
  assign u_flt_if.ready = flt_ready;

  //----------------------------------------------------------------------------
  // Class: arb_err_catcher
  //
  // std_arb unit testbench reference class `arb_err_catcher`.
  //----------------------------------------------------------------------------
  class arb_err_catcher extends uvm_report_catcher;
    `uvm_object_utils(arb_err_catcher)

    bit    arm        = 1'b0;
    string expect_id  = "";
    int    caught_cnt = 0;

    // Function: new
    //
    // Constructs `arb_err_catcher`.
    function new(string name = "arb_err_catcher");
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
  endclass : arb_err_catcher

  //----------------------------------------------------------------------------
  // Class: arb_item_sub
  //
  // std_arb unit testbench reference class `arb_item_sub`.
  //----------------------------------------------------------------------------
  class arb_item_sub extends uvm_subscriber #(std_arb_item #(32'd4));
    `uvm_component_utils(arb_item_sub)

    std_arb_item #(32'd4) items[$];

    // Function: new
    //
    // Constructs `arb_item_sub`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: write
    //
    // Executes `write`.
    virtual function void write(std_arb_item #(32'd4) t);
      std_arb_item #(32'd4) cloned;
      cloned = std_arb_item#(32'd4)::type_id::create("cloned");
      cloned.do_copy(t);
      items.push_back(cloned);
    endfunction : write
  endclass : arb_item_sub

  //----------------------------------------------------------------------------
  // Class: std_arb_test
  //
  // std_arb unit testbench reference class `std_arb_test`.
  //----------------------------------------------------------------------------
  class std_arb_test extends uvm_test;
    `uvm_component_utils(std_arb_test)

    std_arb_monitor #(32'd4) rr_mon;
    std_arb_monitor #(32'd4) wrr_mon;
    std_arb_monitor #(32'd4) sp_mon;
    std_arb_monitor #(32'd4) flt_mon;
    std_arb_ref #(32'd4)     rr_ref;
    std_arb_ref #(32'd4)     wrr_ref;
    std_arb_ref #(32'd4)     sp_ref;
    std_arb_ref #(32'd4)     flt_ref;
    arb_item_sub             rr_sub;
    arb_err_catcher          catcher;

    // Function: new
    //
    // Constructs `std_arb_test`.
    function new(string name = "std_arb_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction : new

    // Function: check_cond
    //
    // Executes `check_cond`.
    function void check_cond(bit cond, string msg);
      if (!cond) begin
        `uvm_fatal("STD_ARB_TEST", msg)
      end
    endfunction : check_cond

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      int unsigned w[0:3];
      super.build_phase(phase);
      w = '{32'd4, 32'd2, 32'd1, 32'd1};

      rr_mon  = std_arb_monitor#(32'd4)::type_id::create("rr_mon", this);
      wrr_mon = std_arb_monitor#(32'd4)::type_id::create("wrr_mon", this);
      sp_mon  = std_arb_monitor#(32'd4)::type_id::create("sp_mon", this);
      flt_mon = std_arb_monitor#(32'd4)::type_id::create("flt_mon", this);
      rr_sub  = arb_item_sub::type_id::create("rr_sub", this);

      rr_ref  = std_arb_ref#(32'd4)::type_id::create("rr_ref");
      wrr_ref = std_arb_ref#(32'd4)::type_id::create("wrr_ref");
      sp_ref  = std_arb_ref#(32'd4)::type_id::create("sp_ref");
      flt_ref = std_arb_ref#(32'd4)::type_id::create("flt_ref");

      rr_ref.set_policy(STD_ARB_ROUND_ROBIN);
      wrr_ref.set_policy(STD_ARB_WEIGHTED_RR);
      wrr_ref.set_weights(w);
      sp_ref.set_policy(STD_ARB_STRICT_PRI);
      flt_ref.set_policy(STD_ARB_ROUND_ROBIN);

      rr_mon.set_vif(u_rr_if);
      rr_mon.set_ref_model(rr_ref);
      rr_mon.set_max_starve_grants(32'd4);

      wrr_mon.set_vif(u_wrr_if);
      wrr_mon.set_ref_model(wrr_ref);
      wrr_mon.set_max_starve_grants(32'd8);

      sp_mon.set_vif(u_sp_if);
      sp_mon.set_ref_model(sp_ref);
      sp_mon.set_max_starve_grants(32'd0);

      flt_mon.set_vif(u_flt_if);
      flt_mon.set_enabled(1'b0);

      catcher = arb_err_catcher::type_id::create("catcher");
      uvm_report_cb::add(null, catcher);
    endfunction : build_phase

    // Function: connect_phase
    //
    // UVM `connect_phase` hook.
    virtual function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      rr_mon.ap.connect(rr_sub.analysis_export);
    endfunction : connect_phase

    // Task: verify_rr_and_items
    //
    // Executes `verify_rr_and_items`.
    task verify_rr_and_items();
      std_arb_item #(32'd4) cmp_item;
      rr_req   <= 4'b1111;
      rr_ready <= 1'b1;
      repeat (8) @(posedge clk);

      rr_ready <= 1'b0;
      repeat (3) @(posedge clk);
      rr_ready <= 1'b1;
      rr_req   <= 4'b1010;
      repeat (4) @(posedge clk);
      rr_req   <= 4'b0000;
      @(posedge clk);

      check_cond(rr_mon.get_total_grants() == 64'd12,
                 "RR arbiter must record 12 accepted grants (zero during ready=0)");
      check_cond(rr_sub.items.size() == 12,
                 "Subscriber must receive all 12 accepted grant items");

      cmp_item = std_arb_item#(32'd4)::type_id::create("cmp_item");
      cmp_item.do_copy(rr_sub.items[0]);
      check_cond(cmp_item.compare(rr_sub.items[0]),
                 "std_arb_item do_copy and do_compare must match");
      check_cond(cmp_item.convert2string() != "",
                 "std_arb_item convert2string must format non-empty text");
    endtask : verify_rr_and_items

    // Task: verify_wrr_shares
    //
    // Executes `verify_wrr_shares`.
    task verify_wrr_shares();
      wrr_req   <= 4'b1111;
      wrr_ready <= 1'b1;
      repeat (32) @(posedge clk);
      @(negedge clk); // Ensure wrr_mon finishes sampling the 32nd edge (IEEE 1800 §4.7)

      check_cond(wrr_mon.get_port_grants(32'd0) == 64'd16, "WRR port 0 must win 16/32");
      check_cond(wrr_mon.get_port_grants(32'd1) == 64'd8,  "WRR port 1 must win 8/32");
      check_cond(wrr_mon.get_port_grants(32'd2) == 64'd4,  "WRR port 2 must win 4/32");
      check_cond(wrr_mon.get_port_grants(32'd3) == 64'd4,  "WRR port 3 must win 4/32");

      wrr_req <= 4'b0110;
      repeat (9) @(posedge clk);
      wrr_req <= 4'b0000;
      @(posedge clk);
      check_cond(wrr_mon.get_error_count() == 32'd0,
                 "WRR sparse replenishment must match std_arb_ref with 0 errors");
    endtask : verify_wrr_shares

    // Task: verify_starvation_and_reset
    //
    // Executes `verify_starvation_and_reset`.
    task verify_starvation_and_reset();
      sp_req <= 4'b1011;
      repeat (3) @(posedge clk);
      sp_req <= 4'b0110;
      repeat (2) @(posedge clk);
      check_cond(sp_mon.get_error_count() == 32'd0,
                 "Strict priority must match std_arb_ref when starvation check is off");

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_ARB_STARVE";
      catcher.caught_cnt = 0;
      sp_mon.set_max_starve_grants(32'd4);
      sp_req <= 4'b1001;
      repeat (6) @(posedge clk);
      sp_req <= 4'b0000;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "Starving strict-priority port 3 must emit STD_ARB_STARVE once");
      catcher.arm = 1'b0;
      sp_mon.set_max_starve_grants(32'd0);

      rst_n <= 1'b0;
      repeat (2) @(posedge clk);
      rst_n <= 1'b1;
      @(posedge clk);
      check_cond(rr_mon.get_reset_count() == 32'd2,
                 "Warm mid-test reset must increment reset_count to 2");
    endtask : verify_starvation_and_reset

    // Task: expect_fault
    //
    // Executes `expect_fault`.
    task expect_fault(
      string      err_id,
      logic [3:0] req_v,
      logic [3:0] gnt_v,
      logic       rdy_v
    );
      catcher.arm        = 1'b1;
      catcher.expect_id  = err_id;
      catcher.caught_cnt = 0;
      flt_req   <= req_v;
      flt_gnt   <= gnt_v;
      flt_ready <= rdy_v;
      @(posedge clk);
      flt_req   <= 4'b0000;
      flt_gnt   <= 4'b0000;
      flt_ready <= 1'b1;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 $sformatf("Fault injection must catch 1 %s error", err_id));
      catcher.arm = 1'b0;
    endtask : expect_fault

    // Task: verify_protocol_faults
    //
    // Executes `verify_protocol_faults`.
    task verify_protocol_faults();
      flt_mon.set_enabled(1'b1);
      expect_fault("STD_ARB_MULTI_GNT",       4'b0101, 4'b0101, 1'b1);
      expect_fault("STD_ARB_UNREQ_GNT",       4'b0001, 4'b0010, 1'b1);
      expect_fault("STD_ARB_IDLE_GNT",        4'b0100, 4'b0000, 1'b1);
      flt_mon.set_ref_model(flt_ref);
      flt_ref.reset();
      expect_fault("STD_ARB_POLICY_MISMATCH", 4'b0011, 4'b0010, 1'b1);
      flt_mon.set_enabled(1'b0);
    endtask : verify_protocol_faults

    // Task: run_phase
    //
    // UVM `run_phase` hook.
    virtual task run_phase(uvm_phase phase);
      phase.raise_objection(this, "std_arb verification");
      rst_n <= 1'b0;
      repeat (2) @(posedge clk);
      rst_n <= 1'b1;
      @(posedge clk);

      verify_rr_and_items();
      verify_wrr_shares();
      verify_starvation_and_reset();
      verify_protocol_faults();

      phase.drop_objection(this, "std_arb verification complete");
    endtask : run_phase

    // Function: final_phase
    //
    // UVM `final_phase` hook.
    virtual function void final_phase(uvm_phase phase);
      uvm_report_server srv = uvm_report_server::get_server();
      super.final_phase(phase);
      if ((srv.get_severity_count(UVM_ERROR) == 0) &&
          (srv.get_severity_count(UVM_FATAL) == 0)) begin
        `uvm_info("STD_ARB_TEST", "UVM TEST PASSED", UVM_NONE)
      end else begin
        `uvm_fatal("STD_ARB_TEST", "UVM TEST FAILED")
      end
    endfunction : final_phase
  endclass : std_arb_test

  initial begin
    run_test();
  end
endmodule : tb_top
