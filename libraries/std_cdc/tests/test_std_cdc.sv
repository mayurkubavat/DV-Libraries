//------------------------------------------------------------------------------
// File: test_std_cdc.sv
// Description: Verilator + UVM 2020.3.1 verification suite for std_cdc_pkg,
//              std_cdc_sync_if, and std_cdc_mcp_if across irrational-ratio
//              asynchronous clocks (7.0ns vs 11.3ns, fast-to-slow and
//              slow-to-fast), Binary-to-Gray metastability jitter crossings,
//              synthesizable 4-phase and 2-phase MCP crossings, and negative
//              fault injections.
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//----------------------------------------------------------------------------
// Module: rtl_bin2gray_tx
//
// std_cdc unit testbench module `rtl_bin2gray_tx`.
//----------------------------------------------------------------------------
module rtl_bin2gray_tx #(
  parameter int unsigned W = 32'd4
) (
  input  logic         src_clk,
  input  logic         src_rst_n,
  input  logic         inc_en,
  output logic [W-1:0] bin_q,
  output logic [W-1:0] gray_q
);
  timeunit 1ns;
  timeprecision 1ps;

  logic [W-1:0] bin_next;
  assign bin_next = bin_q + {{(W-1){1'b0}}, inc_en};

  always_ff @(posedge src_clk or negedge src_rst_n) begin
    if (!src_rst_n) begin
      bin_q  <= '0;
      gray_q <= '0;
    end else if (inc_en) begin
      bin_q  <= bin_next;
      gray_q <= (bin_next >> 1) ^ bin_next;
    end
  end
endmodule : rtl_bin2gray_tx

//----------------------------------------------------------------------------
// Module: rtl_mcp_4phase
//
// std_cdc unit testbench module `rtl_mcp_4phase`.
//----------------------------------------------------------------------------
module rtl_mcp_4phase #(
  parameter int unsigned W = 32'd32
) (
  input  logic         src_clk,
  input  logic         src_rst_n,
  input  logic         tx_valid,
  input  logic [W-1:0] tx_data,
  output logic         tx_ready,
  input  logic         dst_clk,
  input  logic         dst_rst_n,
  output logic         src_req,
  output logic [W-1:0] src_data,
  output logic         src_ack,
  output logic         dst_req,
  output logic         dst_ack,
  output logic         dst_load,
  output logic [W-1:0] dst_data
);
  timeunit 1ns;
  timeprecision 1ps;

  logic         src_req_q;
  logic [W-1:0] src_data_q;
  logic         ack_sync1_q;
  logic         ack_sync2_q;

  logic         req_sync1_q;
  logic         req_sync2_q;
  logic         req_sync2_d_q;
  logic [W-1:0] dst_data_q;

  assign tx_ready = !src_req_q && !ack_sync2_q;
  assign src_req  = src_req_q;
  assign src_data = src_data_q;
  assign src_ack  = ack_sync2_q;

  assign dst_req  = req_sync2_q;
  assign dst_load = req_sync2_q && !req_sync2_d_q;
  assign dst_ack  = req_sync2_d_q;
  assign dst_data = dst_data_q;

  always_ff @(posedge src_clk or negedge src_rst_n) begin
    if (!src_rst_n) begin
      src_req_q   <= 1'b0;
      src_data_q  <= '0;
      ack_sync1_q <= 1'b0;
      ack_sync2_q <= 1'b0;
    end else begin
      ack_sync1_q <= dst_ack;
      ack_sync2_q <= ack_sync1_q;
      if (tx_valid && tx_ready) begin
        src_req_q  <= 1'b1;
        src_data_q <= tx_data;
      end else if (src_req_q && ack_sync2_q) begin
        src_req_q  <= 1'b0;
      end
    end
  end

  always_ff @(posedge dst_clk or negedge dst_rst_n) begin
    if (!dst_rst_n) begin
      req_sync1_q   <= 1'b0;
      req_sync2_q   <= 1'b0;
      req_sync2_d_q <= 1'b0;
      dst_data_q    <= '0;
    end else begin
      req_sync1_q   <= src_req_q;
      req_sync2_q   <= req_sync1_q;
      req_sync2_d_q <= req_sync2_q;
      if (dst_load) begin
        dst_data_q <= src_data_q;
      end
    end
  end
endmodule : rtl_mcp_4phase

//----------------------------------------------------------------------------
// Module: rtl_mcp_2phase
//
// std_cdc unit testbench module `rtl_mcp_2phase`.
//----------------------------------------------------------------------------
module rtl_mcp_2phase #(
  parameter int unsigned W = 32'd32
) (
  input  logic         src_clk,
  input  logic         src_rst_n,
  input  logic         tx_valid,
  input  logic [W-1:0] tx_data,
  output logic         tx_ready,
  input  logic         dst_clk,
  input  logic         dst_rst_n,
  output logic         src_req,
  output logic [W-1:0] src_data,
  output logic         src_ack,
  output logic         dst_req,
  output logic         dst_ack,
  output logic         dst_load,
  output logic [W-1:0] dst_data
);
  timeunit 1ns;
  timeprecision 1ps;

  logic         src_req_q;
  logic [W-1:0] src_data_q;
  logic         ack_sync1_q;
  logic         ack_sync2_q;

  logic         req_sync1_q;
  logic         req_sync2_q;
  logic         dst_ack_q;
  logic [W-1:0] dst_data_q;

  assign tx_ready = (src_req_q == ack_sync2_q);
  assign src_req  = src_req_q;
  assign src_data = src_data_q;
  assign src_ack  = ack_sync2_q;

  assign dst_req  = req_sync2_q;
  assign dst_ack  = dst_ack_q;
  assign dst_load = (req_sync2_q ^ dst_ack_q);
  assign dst_data = dst_data_q;

  always_ff @(posedge src_clk or negedge src_rst_n) begin
    if (!src_rst_n) begin
      src_req_q   <= 1'b0;
      src_data_q  <= '0;
      ack_sync1_q <= 1'b0;
      ack_sync2_q <= 1'b0;
    end else begin
      ack_sync1_q <= dst_ack_q;
      ack_sync2_q <= ack_sync1_q;
      if (tx_valid && tx_ready) begin
        src_req_q  <= ~src_req_q;
        src_data_q <= tx_data;
      end
    end
  end

  always_ff @(posedge dst_clk or negedge dst_rst_n) begin
    if (!dst_rst_n) begin
      req_sync1_q <= 1'b0;
      req_sync2_q <= 1'b0;
      dst_ack_q   <= 1'b0;
      dst_data_q  <= '0;
    end else begin
      req_sync1_q <= src_req_q;
      req_sync2_q <= req_sync1_q;
      if (dst_load) begin
        dst_data_q <= src_data_q;
        dst_ack_q  <= req_sync2_q;
      end
    end
  end
endmodule : rtl_mcp_2phase

//----------------------------------------------------------------------------
// Module: tb_top
//
// std_cdc unit testbench module `tb_top`.
//----------------------------------------------------------------------------
module tb_top;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_cdc_pkg::*;

  // Irrational asynchronous clock periods: 7.0ns (~142.86 MHz) vs 11.3ns (~88.50 MHz)
  logic        clk_fast = 1'b0;
  logic        clk_slow = 1'b0;
  logic        rst_n    = 1'b0;

  always #3.5ns  clk_fast = ~clk_fast;
  always #5.65ns clk_slow = ~clk_slow;

  // 1) Fast-to-slow and slow-to-fast 4-bit Gray pointer transmitters + jitter sync_if
  logic        f2s_inc_en = 1'b0;
  logic [3:0]  f2s_bin_q;
  logic [3:0]  f2s_gray_q;

  logic        s2f_inc_en = 1'b0;
  logic [3:0]  s2f_bin_q;
  logic [3:0]  s2f_gray_q;

  rtl_bin2gray_tx #(.W(32'd4)) u_f2s_gray_tx (
    .src_clk   (clk_fast),
    .src_rst_n (rst_n),
    .inc_en    (f2s_inc_en),
    .bin_q     (f2s_bin_q),
    .gray_q    (f2s_gray_q)
  );

  rtl_bin2gray_tx #(.W(32'd4)) u_s2f_gray_tx (
    .src_clk   (clk_slow),
    .src_rst_n (rst_n),
    .inc_en    (s2f_inc_en),
    .bin_q     (s2f_bin_q),
    .gray_q    (s2f_gray_q)
  );

  std_cdc_sync_if #(.W(32'd4), .STAGES(32'd2)) u_f2s_sync_if (
    .src_clk   (clk_fast),
    .src_rst_n (rst_n),
    .dst_clk   (clk_slow),
    .dst_rst_n (rst_n)
  );
  assign u_f2s_sync_if.src_sig = f2s_gray_q;
  assign u_f2s_sync_if.dst_sig = u_f2s_sync_if.sync_model_out;

  std_cdc_sync_if #(.W(32'd4), .STAGES(32'd2)) u_s2f_sync_if (
    .src_clk   (clk_slow),
    .src_rst_n (rst_n),
    .dst_clk   (clk_fast),
    .dst_rst_n (rst_n)
  );
  assign u_s2f_sync_if.src_sig = s2f_gray_q;
  assign u_s2f_sync_if.dst_sig = u_s2f_sync_if.sync_model_out;

  // 2) 4-phase MCP (fast-to-slow and slow-to-fast) and 2-phase MCP (fast-to-slow)
  logic        mcp4_f2s_valid = 1'b0;
  logic [31:0] mcp4_f2s_data  = 32'd0;
  logic        mcp4_f2s_ready;

  std_cdc_mcp_if #(.W(32'd32)) u_mcp4_f2s_if (
    .src_clk   (clk_fast),
    .src_rst_n (rst_n),
    .dst_clk   (clk_slow),
    .dst_rst_n (rst_n)
  );

  rtl_mcp_4phase #(.W(32'd32)) u_mcp4_f2s (
    .src_clk   (clk_fast),
    .src_rst_n (rst_n),
    .tx_valid  (mcp4_f2s_valid),
    .tx_data   (mcp4_f2s_data),
    .tx_ready  (mcp4_f2s_ready),
    .dst_clk   (clk_slow),
    .dst_rst_n (rst_n),
    .src_req   (u_mcp4_f2s_if.src_req),
    .src_data  (u_mcp4_f2s_if.src_data),
    .src_ack   (u_mcp4_f2s_if.src_ack),
    .dst_req   (u_mcp4_f2s_if.dst_req),
    .dst_ack   (u_mcp4_f2s_if.dst_ack),
    .dst_load  (u_mcp4_f2s_if.dst_load),
    .dst_data  (u_mcp4_f2s_if.dst_data)
  );

  logic        mcp4_s2f_valid = 1'b0;
  logic [31:0] mcp4_s2f_data  = 32'd0;
  logic        mcp4_s2f_ready;

  std_cdc_mcp_if #(.W(32'd32)) u_mcp4_s2f_if (
    .src_clk   (clk_slow),
    .src_rst_n (rst_n),
    .dst_clk   (clk_fast),
    .dst_rst_n (rst_n)
  );

  rtl_mcp_4phase #(.W(32'd32)) u_mcp4_s2f (
    .src_clk   (clk_slow),
    .src_rst_n (rst_n),
    .tx_valid  (mcp4_s2f_valid),
    .tx_data   (mcp4_s2f_data),
    .tx_ready  (mcp4_s2f_ready),
    .dst_clk   (clk_fast),
    .dst_rst_n (rst_n),
    .src_req   (u_mcp4_s2f_if.src_req),
    .src_data  (u_mcp4_s2f_if.src_data),
    .src_ack   (u_mcp4_s2f_if.src_ack),
    .dst_req   (u_mcp4_s2f_if.dst_req),
    .dst_ack   (u_mcp4_s2f_if.dst_ack),
    .dst_load  (u_mcp4_s2f_if.dst_load),
    .dst_data  (u_mcp4_s2f_if.dst_data)
  );

  logic        mcp2_f2s_valid = 1'b0;
  logic [31:0] mcp2_f2s_data  = 32'd0;
  logic        mcp2_f2s_ready;

  std_cdc_mcp_if #(.W(32'd32)) u_mcp2_f2s_if (
    .src_clk   (clk_fast),
    .src_rst_n (rst_n),
    .dst_clk   (clk_slow),
    .dst_rst_n (rst_n)
  );

  rtl_mcp_2phase #(.W(32'd32)) u_mcp2_f2s (
    .src_clk   (clk_fast),
    .src_rst_n (rst_n),
    .tx_valid  (mcp2_f2s_valid),
    .tx_data   (mcp2_f2s_data),
    .tx_ready  (mcp2_f2s_ready),
    .dst_clk   (clk_slow),
    .dst_rst_n (rst_n),
    .src_req   (u_mcp2_f2s_if.src_req),
    .src_data  (u_mcp2_f2s_if.src_data),
    .src_ack   (u_mcp2_f2s_if.src_ack),
    .dst_req   (u_mcp2_f2s_if.dst_req),
    .dst_ack   (u_mcp2_f2s_if.dst_ack),
    .dst_load  (u_mcp2_f2s_if.dst_load),
    .dst_data  (u_mcp2_f2s_if.dst_data)
  );

  // 3) Dedicated fault-injection interfaces (fast src_clk -> slow dst_clk)
  logic [3:0]  flt_sync_src = 4'b0000;
  std_cdc_sync_if #(.W(32'd4), .STAGES(32'd2)) u_flt_sync_if (
    .src_clk   (clk_fast),
    .src_rst_n (rst_n),
    .dst_clk   (clk_slow),
    .dst_rst_n (rst_n)
  );
  assign u_flt_sync_if.src_sig = flt_sync_src;
  assign u_flt_sync_if.dst_sig = u_flt_sync_if.sync_model_out;

  logic        flt_mcp_src_req  = 1'b0;
  logic [31:0] flt_mcp_src_data = 32'd0;
  logic        flt_mcp_src_ack  = 1'b0;
  logic        flt_mcp_dst_req  = 1'b0;
  logic        flt_mcp_dst_ack  = 1'b0;
  logic        flt_mcp_dst_load = 1'b0;
  logic [31:0] flt_mcp_dst_data = 32'd0;

  std_cdc_mcp_if #(.W(32'd32)) u_flt_mcp_if (
    .src_clk   (clk_fast),
    .src_rst_n (rst_n),
    .dst_clk   (clk_slow),
    .dst_rst_n (rst_n)
  );
  assign u_flt_mcp_if.src_req  = flt_mcp_src_req;
  assign u_flt_mcp_if.src_data = flt_mcp_src_data;
  assign u_flt_mcp_if.src_ack  = flt_mcp_src_ack;
  assign u_flt_mcp_if.dst_req  = flt_mcp_dst_req;
  assign u_flt_mcp_if.dst_ack  = flt_mcp_dst_ack;
  assign u_flt_mcp_if.dst_load = flt_mcp_dst_load;
  assign u_flt_mcp_if.dst_data = flt_mcp_dst_data;

  //----------------------------------------------------------------------------
  // Class: cdc_err_catcher
  //
  // std_cdc unit testbench reference class `cdc_err_catcher`.
  //----------------------------------------------------------------------------
  class cdc_err_catcher extends uvm_report_catcher;
    `uvm_object_utils(cdc_err_catcher)

    bit    arm        = 1'b0;
    string expect_id  = "";
    int    caught_cnt = 0;

    // Function: new
    //
    // Constructs `cdc_err_catcher`.
    function new(string name = "cdc_err_catcher");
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
  endclass : cdc_err_catcher

  //----------------------------------------------------------------------------
  // Class: cdc_item_sub
  //
  // std_cdc unit testbench reference class `cdc_item_sub`.
  //----------------------------------------------------------------------------
  class cdc_item_sub #(int unsigned W = 32'd32) extends uvm_subscriber #(std_cdc_item #(W));
    `uvm_component_param_utils(cdc_item_sub #(W))

    std_cdc_item #(W) items[$];

    // Function: new
    //
    // Constructs `cdc_item_sub`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: write
    //
    // Executes `write`.
    virtual function void write(std_cdc_item #(W) t);
      std_cdc_item #(W) cloned;
      cloned = std_cdc_item#(W)::type_id::create("cloned");
      cloned.do_copy(t);
      items.push_back(cloned);
    endfunction : write
  endclass : cdc_item_sub

  //----------------------------------------------------------------------------
  // Class: std_cdc_test
  //
  // std_cdc unit testbench reference class `std_cdc_test`.
  //----------------------------------------------------------------------------
  class std_cdc_test extends uvm_test;
    `uvm_component_utils(std_cdc_test)

    std_cdc_sync_monitor #(32'd4, 32'd2) f2s_sync_mon;
    std_cdc_sync_monitor #(32'd4, 32'd2) s2f_sync_mon;
    std_cdc_sync_monitor #(32'd4, 32'd2) flt_sync_mon;

    std_cdc_mcp_monitor #(32'd32)        mcp4_f2s_mon;
    std_cdc_mcp_monitor #(32'd32)        mcp4_s2f_mon;
    std_cdc_mcp_monitor #(32'd32)        mcp2_f2s_mon;
    std_cdc_mcp_monitor #(32'd32)        flt_mcp_mon;

    cdc_item_sub #(32'd4)                f2s_sync_sub;
    cdc_item_sub #(32'd32)               mcp4_f2s_sub;
    cdc_item_sub #(32'd32)               mcp4_s2f_sub;
    cdc_item_sub #(32'd32)               mcp2_f2s_sub;

    cdc_err_catcher                      catcher;

    // Function: new
    //
    // Constructs `std_cdc_test`.
    function new(string name = "std_cdc_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction : new

    // Function: check_cond
    //
    // Executes `check_cond`.
    function void check_cond(bit cond, string msg);
      if (!cond) begin
        `uvm_fatal("STD_CDC_TEST", msg)
      end
    endfunction : check_cond

    // Function: gray2bin4
    //
    // Executes `gray2bin4`.
    function automatic logic [3:0] gray2bin4(logic [3:0] g);
      logic [3:0] b;
      b[3] = g[3];
      b[2] = b[3] ^ g[2];
      b[1] = b[2] ^ g[1];
      b[0] = b[1] ^ g[0];
      return b;
    endfunction : gray2bin4

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);

      f2s_sync_mon = std_cdc_sync_monitor#(32'd4, 32'd2)::type_id::create("f2s_sync_mon", this);
      s2f_sync_mon = std_cdc_sync_monitor#(32'd4, 32'd2)::type_id::create("s2f_sync_mon", this);
      flt_sync_mon = std_cdc_sync_monitor#(32'd4, 32'd2)::type_id::create("flt_sync_mon", this);

      mcp4_f2s_mon = std_cdc_mcp_monitor#(32'd32)::type_id::create("mcp4_f2s_mon", this);
      mcp4_s2f_mon = std_cdc_mcp_monitor#(32'd32)::type_id::create("mcp4_s2f_mon", this);
      mcp2_f2s_mon = std_cdc_mcp_monitor#(32'd32)::type_id::create("mcp2_f2s_mon", this);
      flt_mcp_mon  = std_cdc_mcp_monitor#(32'd32)::type_id::create("flt_mcp_mon", this);

      f2s_sync_sub = cdc_item_sub#(32'd4)::type_id::create("f2s_sync_sub", this);
      mcp4_f2s_sub = cdc_item_sub#(32'd32)::type_id::create("mcp4_f2s_sub", this);
      mcp4_s2f_sub = cdc_item_sub#(32'd32)::type_id::create("mcp4_s2f_sub", this);
      mcp2_f2s_sub = cdc_item_sub#(32'd32)::type_id::create("mcp2_f2s_sub", this);

      f2s_sync_mon.set_vif(u_f2s_sync_if);
      f2s_sync_mon.set_mode(STD_CDC_GRAY_BUS);
      f2s_sync_mon.set_min_src_hold_cycles(32'd2);

      s2f_sync_mon.set_vif(u_s2f_sync_if);
      s2f_sync_mon.set_mode(STD_CDC_GRAY_BUS);
      s2f_sync_mon.set_min_src_hold_cycles(32'd2);

      flt_sync_mon.set_vif(u_flt_sync_if);
      flt_sync_mon.set_enabled(1'b0);

      mcp4_f2s_mon.set_vif(u_mcp4_f2s_if);
      mcp4_f2s_mon.set_mode(STD_CDC_FOUR_PHASE);

      mcp4_s2f_mon.set_vif(u_mcp4_s2f_if);
      mcp4_s2f_mon.set_mode(STD_CDC_FOUR_PHASE);

      mcp2_f2s_mon.set_vif(u_mcp2_f2s_if);
      mcp2_f2s_mon.set_mode(STD_CDC_TWO_PHASE);

      flt_mcp_mon.set_vif(u_flt_mcp_if);
      flt_mcp_mon.set_enabled(1'b0);

      catcher = cdc_err_catcher::type_id::create("catcher");
      uvm_report_cb::add(null, catcher);
    endfunction : build_phase

    // Function: connect_phase
    //
    // UVM `connect_phase` hook.
    virtual function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      f2s_sync_mon.ap.connect(f2s_sync_sub.analysis_export);
      mcp4_f2s_mon.ap.connect(mcp4_f2s_sub.analysis_export);
      mcp4_s2f_mon.ap.connect(mcp4_s2f_sub.analysis_export);
      mcp2_f2s_mon.ap.connect(mcp2_f2s_sub.analysis_export);
    endfunction : connect_phase

    // Task: verify_gray_jitter_crossings
    //
    // Executes `verify_gray_jitter_crossings`.
    task verify_gray_jitter_crossings();
      logic [3:0] prev_dst_gray;
      logic [3:0] prev_dst_bin;

      u_f2s_sync_if.jitter_en = 1'b1;
      u_s2f_sync_if.jitter_en = 1'b1;

      // Fast-to-slow (7.0ns -> 11.3ns): step 32 Gray states, holding each 4 src_clk cycles (28ns)
      for (int unsigned step = 32'd0; step < 32'd32; step++) begin
        @(posedge clk_fast);
        f2s_inc_en <= 1'b1;
        @(posedge clk_fast);
        f2s_inc_en <= 1'b0;
        repeat (3) @(posedge clk_fast);
      end
      repeat (6) @(posedge clk_slow);

      // Slow-to-fast (11.3ns -> 7.0ns): step 20 Gray states, holding each 2 src_clk cycles (22.6ns)
      for (int unsigned step = 32'd0; step < 32'd20; step++) begin
        @(posedge clk_slow);
        s2f_inc_en <= 1'b1;
        @(posedge clk_slow);
        s2f_inc_en <= 1'b0;
        @(posedge clk_slow);
      end
      repeat (6) @(posedge clk_fast);

      check_cond(f2s_sync_mon.get_src_transitions() == 64'd32,
                 "Fast-to-slow Gray TX must record 32 source transitions");
      check_cond(f2s_sync_mon.get_dst_transitions() == 64'd32,
                 "Fast-to-slow Gray RX must observe all 32 Gray steps without loss");
      check_cond(f2s_sync_mon.get_gray_checks() == 64'd32,
                 "Fast-to-slow Gray monitor must evaluate 32 Gray checks");
      check_cond(f2s_sync_mon.get_jitter_skew_count() > 64'd0,
                 "LFSR metastability jitter model must inject +1 cycle skew events");
      check_cond(f2s_sync_mon.get_error_count() == 32'd0,
                 "Gray pointer must cross jittered sync_if with 0 errors");

      check_cond(s2f_sync_mon.get_src_transitions() == 64'd20,
                 "Slow-to-fast Gray TX must record 20 source transitions");
      check_cond(s2f_sync_mon.get_dst_transitions() == 64'd20,
                 "Slow-to-fast Gray RX must observe all 20 Gray steps");
      check_cond(s2f_sync_mon.get_error_count() == 32'd0,
                 "Slow-to-fast Gray crossing must have 0 errors");

      // Prove every destination Gray transition under +/-1 cycle per-bit skew stayed 1-bit adjacent
      prev_dst_gray = 4'b0000;
      prev_dst_bin  = 4'd0;
      for (int i = 0; i < f2s_sync_sub.items.size(); i++) begin
        logic [3:0] cur_gray;
        logic [3:0] cur_bin;
        cur_gray = f2s_sync_sub.items[i].data;
        cur_bin  = gray2bin4(cur_gray);
        check_cond($onehot(cur_gray ^ prev_dst_gray),
                   "Jittered Gray destination output must never jump >1 bit");
        check_cond(cur_bin == ((prev_dst_bin + 4'd1) & 4'hF),
                   "Decoded Gray pointer must increment strictly modulo 16");
        prev_dst_gray = cur_gray;
        prev_dst_bin  = cur_bin;
      end
    endtask : verify_gray_jitter_crossings

    // Task: verify_mcp_crossings
    //
    // Executes `verify_mcp_crossings`.
    task verify_mcp_crossings();
      std_cdc_item #(32'd32) cmp_item;

      // 1) 4-phase MCP fast-to-slow (7.0ns -> 11.3ns)
      for (int unsigned k = 32'd0; k < 32'd12; k++) begin
        logic [31:0] payload;
        payload = 32'hA500_0000 | (k * 32'h0001_0101);
        @(posedge clk_fast);
        while (!mcp4_f2s_ready) begin
          @(posedge clk_fast);
        end
        mcp4_f2s_valid <= 1'b1;
        mcp4_f2s_data  <= payload;
        @(posedge clk_fast);
        mcp4_f2s_valid <= 1'b0;
      end
      repeat (10) @(posedge clk_slow);
      while (!mcp4_f2s_ready) begin
        @(posedge clk_fast);
      end

      // 2) 4-phase MCP slow-to-fast (11.3ns -> 7.0ns)
      for (int unsigned k = 32'd0; k < 32'd10; k++) begin
        logic [31:0] payload;
        payload = 32'h5A00_0000 | (k * 32'h0002_0304);
        @(posedge clk_slow);
        while (!mcp4_s2f_ready) begin
          @(posedge clk_slow);
        end
        mcp4_s2f_valid <= 1'b1;
        mcp4_s2f_data  <= payload;
        @(posedge clk_slow);
        mcp4_s2f_valid <= 1'b0;
      end
      repeat (10) @(posedge clk_fast);
      while (!mcp4_s2f_ready) begin
        @(posedge clk_slow);
      end

      // 3) 2-phase toggle MCP fast-to-slow (7.0ns -> 11.3ns)
      for (int unsigned k = 32'd0; k < 32'd16; k++) begin
        logic [31:0] payload;
        payload = 32'hC300_0000 ^ (k * 32'h1111_2223);
        @(posedge clk_fast);
        while (!mcp2_f2s_ready) begin
          @(posedge clk_fast);
        end
        mcp2_f2s_valid <= 1'b1;
        mcp2_f2s_data  <= payload;
        @(posedge clk_fast);
        mcp2_f2s_valid <= 1'b0;
      end
      repeat (10) @(posedge clk_slow);
      while (!mcp2_f2s_ready) begin
        @(posedge clk_fast);
      end

      check_cond(mcp4_f2s_mon.get_transfer_count() == 64'd12,
                 "4-phase F2S MCP must capture all 12 transfers");
      check_cond(mcp4_f2s_sub.items.size() == 12,
                 "4-phase F2S subscriber must receive 12 items");
      check_cond(mcp4_f2s_mon.get_min_latency_ns() > 0.0,
                 "4-phase F2S min latency must be > 0 ns");
      check_cond(mcp4_f2s_mon.get_max_latency_ns() >= mcp4_f2s_mon.get_min_latency_ns(),
                 "4-phase F2S max latency must be >= min latency");
      check_cond(mcp4_f2s_mon.get_error_count() == 32'd0,
                 "4-phase F2S MCP must complete with 0 errors");

      check_cond(mcp4_s2f_mon.get_transfer_count() == 64'd10,
                 "4-phase S2F MCP must capture all 10 transfers");
      check_cond(mcp4_s2f_mon.get_error_count() == 32'd0,
                 "4-phase S2F MCP must complete with 0 errors");

      check_cond(mcp2_f2s_mon.get_transfer_count() == 64'd16,
                 "2-phase F2S MCP must capture all 16 transfers");
      check_cond(mcp2_f2s_sub.items.size() == 16,
                 "2-phase F2S subscriber must receive 16 items");
      check_cond(mcp2_f2s_mon.get_error_count() == 32'd0,
                 "2-phase F2S MCP must complete with 0 errors");

      for (int unsigned k = 32'd0; k < 32'd12; k++) begin
        logic [31:0] exp_d;
        exp_d = 32'hA500_0000 | (k * 32'h0001_0101);
        check_cond(mcp4_f2s_sub.items[k].data === exp_d,
                   "4-phase F2S payload order and value must match exactly");
      end

      for (int unsigned k = 32'd0; k < 32'd16; k++) begin
        logic [31:0] exp_d;
        exp_d = 32'hC300_0000 ^ (k * 32'h1111_2223);
        check_cond(mcp2_f2s_sub.items[k].data === exp_d,
                   "2-phase F2S payload order and value must match exactly");
      end

      cmp_item = std_cdc_item#(32'd32)::type_id::create("cmp_item");
      cmp_item.do_copy(mcp4_f2s_sub.items[0]);
      check_cond(cmp_item.compare(mcp4_f2s_sub.items[0]),
                 "std_cdc_item do_copy and do_compare must match");
      check_cond(cmp_item.convert2string() != "",
                 "std_cdc_item convert2string must return non-empty diagnostics");
    endtask : verify_mcp_crossings

    // Task: verify_warm_reset
    //
    // Executes `verify_warm_reset`.
    task verify_warm_reset();
      rst_n <= 1'b0;
      repeat (3) @(posedge clk_slow);
      rst_n <= 1'b1;
      repeat (2) @(posedge clk_slow);
      check_cond(f2s_sync_mon.get_reset_count() == 32'd2,
                 "Warm mid-test reset must increment sync monitor reset_count to 2");
      check_cond(mcp4_f2s_mon.get_reset_count() == 32'd2,
                 "Warm mid-test reset must increment MCP monitor reset_count to 2");
    endtask : verify_warm_reset

    // Task: verify_sync_faults
    //
    // Executes `verify_sync_faults`.
    task verify_sync_faults();
      longint unsigned dst_before;

      // 1) STD_CDC_GLITCH_PULSE: 1-cycle fast src_clk (7.0ns) pulse swallowed by slow dst_clk (11.3ns)
      flt_sync_src <= 4'b0000;
      flt_sync_mon.set_mode(STD_CDC_SINGLE_BIT);
      flt_sync_mon.set_min_src_hold_cycles(32'd2);
      flt_sync_mon.set_check_dst_capture(1'b1);
      flt_sync_mon.set_enabled(1'b1);
      repeat (3) @(posedge clk_fast);

      // Align to a fast posedge 0.1..4.0ns after a slow posedge so the 7.0ns pulse ends < 11.3ns
      forever begin
        realtime ts;
        @(posedge clk_slow);
        ts = $realtime;
        @(posedge clk_fast);
        if ((($realtime - ts) > 0.1) && (($realtime - ts) < 4.0)) begin
          break;
        end
      end
      dst_before         = flt_sync_mon.get_dst_transitions();
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_CDC_GLITCH_PULSE";
      catcher.caught_cnt = 0;

      flt_sync_src <= 4'b0001;
      @(posedge clk_fast);
      flt_sync_src <= 4'b0000;
      #2ps;

      check_cond(catcher.caught_cnt == 1,
                 "1-cycle fast glitch pulse must emit exactly 1 STD_CDC_GLITCH_PULSE");
      catcher.arm = 1'b0;
      repeat (4) @(posedge clk_slow);
      check_cond(flt_sync_mon.get_dst_transitions() == dst_before,
                 "Narrow fast-domain pulse aligned between slow edges is swallowed by dst_clk");

      // 2) STD_CDC_GRAY_VIOLATION: binary jump 4'b0011 -> 4'b0100
      flt_sync_mon.set_mode(STD_CDC_GRAY_BUS);
      @(posedge clk_fast);
      flt_sync_src <= 4'b0001;
      repeat (4) @(posedge clk_fast);
      flt_sync_src <= 4'b0011;
      repeat (4) @(posedge clk_fast);

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_CDC_GRAY_VIOLATION";
      catcher.caught_cnt = 0;
      flt_sync_src <= 4'b0100;
      #2ps;
      check_cond(catcher.caught_cnt == 1,
                 "Binary jump 4'b0011 -> 4'b0100 must emit exactly 1 STD_CDC_GRAY_VIOLATION");
      catcher.arm = 1'b0;
      repeat (4) @(posedge clk_fast);

      // 3) STD_CDC_SRC_X: synthetic X injection for 1 src_clk edge
      @(posedge clk_fast);
      #2ps;
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_CDC_SRC_X";
      catcher.caught_cnt = 0;
      flt_sync_mon.set_x_inject(1'b1);
      @(posedge clk_fast);
      #2ps;
      flt_sync_mon.set_x_inject(1'b0);
      check_cond(catcher.caught_cnt == 1,
                 "X injection on src_sig must emit exactly 1 STD_CDC_SRC_X");
      catcher.arm = 1'b0;

      flt_sync_mon.set_enabled(1'b0);
      flt_sync_src <= 4'b0000;
      @(posedge clk_fast);
    endtask : verify_sync_faults

    // Task: reset_flt_mcp_pins
    //
    // Executes `reset_flt_mcp_pins`.
    task reset_flt_mcp_pins();
      flt_mcp_mon.set_enabled(1'b0);
      flt_mcp_src_req  <= 1'b0;
      flt_mcp_src_data <= 32'd0;
      flt_mcp_src_ack  <= 1'b0;
      flt_mcp_dst_req  <= 1'b0;
      flt_mcp_dst_ack  <= 1'b0;
      flt_mcp_dst_load <= 1'b0;
      flt_mcp_dst_data <= 32'd0;
      repeat (2) @(posedge clk_fast);
    endtask : reset_flt_mcp_pins

    // Task: verify_mcp_faults
    //
    // Executes `verify_mcp_faults`.
    task verify_mcp_faults();
      // 1) STD_CDC_MCP_DATA_UNSTABLE: src_data mutates while in flight
      reset_flt_mcp_pins();
      flt_mcp_mon.set_mode(STD_CDC_FOUR_PHASE);
      flt_mcp_mon.set_enabled(1'b1);
      repeat (2) @(posedge clk_fast);

      flt_mcp_src_req  <= 1'b1;
      flt_mcp_src_data <= 32'hCAFE_1234;
      @(posedge clk_fast);
      #2ps;

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_CDC_MCP_DATA_UNSTABLE";
      catcher.caught_cnt = 0;
      @(posedge clk_fast);
      flt_mcp_src_data <= 32'hDEAD_BEEF;
      #2ps;
      check_cond(catcher.caught_cnt == 1,
                 "In-flight src_data change must emit 1 STD_CDC_MCP_DATA_UNSTABLE");
      catcher.arm = 1'b0;

      // 2) STD_CDC_MCP_REQ_PROTO (4-phase): early src_req drop 1->0 before src_ack=1
      reset_flt_mcp_pins();
      flt_mcp_mon.set_mode(STD_CDC_FOUR_PHASE);
      flt_mcp_mon.set_enabled(1'b1);
      repeat (2) @(posedge clk_fast);

      flt_mcp_src_req  <= 1'b1;
      flt_mcp_src_data <= 32'h1122_3344;
      @(posedge clk_fast);
      #2ps;

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_CDC_MCP_REQ_PROTO";
      catcher.caught_cnt = 0;
      @(posedge clk_fast);
      flt_mcp_src_req <= 1'b0;
      #2ps;
      check_cond(catcher.caught_cnt == 1,
                 "Early 4-phase src_req drop must emit 1 STD_CDC_MCP_REQ_PROTO");
      catcher.arm = 1'b0;

      // 3) STD_CDC_MCP_REQ_PROTO (2-phase): double-toggle while src_req !== src_ack
      reset_flt_mcp_pins();
      flt_mcp_mon.set_mode(STD_CDC_TWO_PHASE);
      flt_mcp_mon.set_enabled(1'b1);
      repeat (2) @(posedge clk_fast);

      flt_mcp_src_req  <= 1'b1;
      flt_mcp_src_data <= 32'h5566_7788;
      @(posedge clk_fast);
      #2ps;

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_CDC_MCP_REQ_PROTO";
      catcher.caught_cnt = 0;
      @(posedge clk_fast);
      flt_mcp_src_req <= 1'b0;
      #2ps;
      check_cond(catcher.caught_cnt == 1,
                 "2-phase double-toggle before ack must emit 1 STD_CDC_MCP_REQ_PROTO");
      catcher.arm = 1'b0;

      // 4) STD_CDC_MCP_DATA_MISMATCH: corrupted dst_data latched on dst_load
      reset_flt_mcp_pins();
      flt_mcp_mon.set_mode(STD_CDC_FOUR_PHASE);
      flt_mcp_mon.set_enabled(1'b1);
      repeat (2) @(posedge clk_fast);

      flt_mcp_src_req  <= 1'b1;
      flt_mcp_src_data <= 32'hABCD_EF01;
      @(posedge clk_fast);
      #2ps;

      @(posedge clk_slow);
      flt_mcp_dst_load <= 1'b1;
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_CDC_MCP_DATA_MISMATCH";
      catcher.caught_cnt = 0;

      @(posedge clk_slow);
      flt_mcp_dst_load <= 1'b0;
      flt_mcp_dst_data <= 32'hBAD0_CAFE;
      #2ps;
      check_cond(catcher.caught_cnt == 1,
                 "Corrupted dst_data on dst_load must emit 1 STD_CDC_MCP_DATA_MISMATCH");
      catcher.arm = 1'b0;

      reset_flt_mcp_pins();
    endtask : verify_mcp_faults

    // Task: run_phase
    //
    // UVM `run_phase` hook.
    virtual task run_phase(uvm_phase phase);
      phase.raise_objection(this, "std_cdc verification");
      rst_n <= 1'b0;
      repeat (3) @(posedge clk_slow);
      rst_n <= 1'b1;
      repeat (2) @(posedge clk_slow);

      verify_gray_jitter_crossings();
      verify_mcp_crossings();
      verify_warm_reset();
      verify_sync_faults();
      verify_mcp_faults();

      phase.drop_objection(this, "std_cdc verification complete");
    endtask : run_phase

    // Function: final_phase
    //
    // UVM `final_phase` hook.
    virtual function void final_phase(uvm_phase phase);
      uvm_report_server srv = uvm_report_server::get_server();
      super.final_phase(phase);
      if ((srv.get_severity_count(UVM_ERROR) == 0) &&
          (srv.get_severity_count(UVM_FATAL) == 0)) begin
        `uvm_info("STD_CDC_TEST", "UVM TEST PASSED", UVM_NONE)
      end else begin
        `uvm_fatal("STD_CDC_TEST", "UVM TEST FAILED")
      end
    endfunction : final_phase
  endclass : std_cdc_test

  initial begin
    run_test();
  end
endmodule : tb_top
