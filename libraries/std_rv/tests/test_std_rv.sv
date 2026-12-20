//------------------------------------------------------------------------------
// File: test_std_rv.sv
// Description: Verilator 5.052 + UVM 2020.3.1 verification suite for std_rv_pkg
//              and std_rv_if over a 2-stage RTL skid-buffer pipeline.
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

package std_rv_test_types_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  typedef struct packed {
    logic [7:0]  pkt_id;
    logic [1:0]  qos;
    logic [31:0] addr;
    logic [15:0] data;
  } rv_pkt_t;
endpackage : std_rv_test_types_pkg

//----------------------------------------------------------------------------
// Module: rv_skid_stage
//
// std_rv unit testbench module `rv_skid_stage`.
//----------------------------------------------------------------------------
module rv_skid_stage #(
  type T = logic [31:0]
) (
  input  logic clk,
  input  logic rst_n,
  input  logic in_valid,
  output logic in_ready,
  input  T     in_data,
  output logic out_valid,
  input  logic out_ready,
  output T     out_data
);
  timeunit 1ns;
  timeprecision 1ps;

  logic m_valid_q;
  T     m_data_q;
  logic s_valid_q;
  T     s_data_q;

  logic push;
  logic pop;

  assign in_ready  = ~s_valid_q;
  assign out_valid = m_valid_q;
  assign out_data  = m_data_q;

  assign push = in_valid && in_ready;
  assign pop  = out_valid && out_ready;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      m_valid_q <= 1'b0;
      m_data_q  <= '0;
      s_valid_q <= 1'b0;
      s_data_q  <= '0;
    end else begin
      if (!m_valid_q) begin
        if (push) begin
          m_valid_q <= 1'b1;
          m_data_q  <= in_data;
        end
      end else if (!s_valid_q) begin
        if (push && pop) begin
          m_valid_q <= 1'b1;
          m_data_q  <= in_data;
        end else if (push && !pop) begin
          s_valid_q <= 1'b1;
          s_data_q  <= in_data;
        end else if (!push && pop) begin
          m_valid_q <= 1'b0;
        end
      end else begin
        if (pop) begin
          m_valid_q <= 1'b1;
          m_data_q  <= s_data_q;
          s_valid_q <= 1'b0;
        end
      end
    end
  end
endmodule : rv_skid_stage

//----------------------------------------------------------------------------
// Module: rv_skid_pipe_2stage
//
// std_rv unit testbench module `rv_skid_pipe_2stage`.
//----------------------------------------------------------------------------
module rv_skid_pipe_2stage #(
  type T = logic [31:0]
) (
  input  logic clk,
  input  logic rst_n,
  input  logic in_valid,
  output logic in_ready,
  input  T     in_data,
  output logic mid_valid,
  output logic mid_ready,
  output T     mid_data,
  output logic out_valid,
  input  logic out_ready,
  output T     out_data
);
  timeunit 1ns;
  timeprecision 1ps;

  rv_skid_stage #(
    .T (T)
  ) u_stage0 (
    .clk       (clk),
    .rst_n     (rst_n),
    .in_valid  (in_valid),
    .in_ready  (in_ready),
    .in_data   (in_data),
    .out_valid (mid_valid),
    .out_ready (mid_ready),
    .out_data  (mid_data)
  );

  rv_skid_stage #(
    .T (T)
  ) u_stage1 (
    .clk       (clk),
    .rst_n     (rst_n),
    .in_valid  (mid_valid),
    .in_ready  (mid_ready),
    .in_data   (mid_data),
    .out_valid (out_valid),
    .out_ready (out_ready),
    .out_data  (out_data)
  );
endmodule : rv_skid_pipe_2stage

//----------------------------------------------------------------------------
// Module: tb_top
//
// std_rv unit testbench module `tb_top`.
//----------------------------------------------------------------------------
module tb_top;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_uvm_pkg::*;
  import std_rv_pkg::*;
  import std_rv_test_types_pkg::*;

  logic clk   = 1'b0;
  logic rst_n = 1'b0;

  always #5ns clk = ~clk;

  std_rv_if #(rv_pkt_t) src_if (.clk(clk), .rst_n(rst_n));
  std_rv_if #(rv_pkt_t) mid_if (.clk(clk), .rst_n(rst_n));
  std_rv_if #(rv_pkt_t) dst_if (.clk(clk), .rst_n(rst_n));
  std_rv_if #(rv_pkt_t) err_if (.clk(clk), .rst_n(rst_n));

  rv_skid_pipe_2stage #(
    .T (rv_pkt_t)
  ) u_dut (
    .clk       (clk),
    .rst_n     (rst_n),
    .in_valid  (src_if.valid),
    .in_ready  (src_if.ready),
    .in_data   (src_if.data),
    .mid_valid (mid_if.valid),
    .mid_ready (mid_if.ready),
    .mid_data  (mid_if.data),
    .out_valid (dst_if.valid),
    .out_ready (dst_if.ready),
    .out_data  (dst_if.data)
  );

  //----------------------------------------------------------------------------
  // Class: rv_err_catcher
  //
  // std_rv unit testbench reference class `rv_err_catcher`.
  //----------------------------------------------------------------------------
  class rv_err_catcher extends uvm_report_catcher;
    `uvm_object_utils(rv_err_catcher)

    bit    arm        = 1'b0;
    string expect_id  = "";
    int    caught_cnt = 0;

    // Function: new
    //
    // Constructs `rv_err_catcher`.
    function new(string name = "rv_err_catcher");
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
  endclass : rv_err_catcher

  //----------------------------------------------------------------------------
  // Class: rv_stream_collector
  //
  // std_rv unit testbench reference class `rv_stream_collector`.
  //----------------------------------------------------------------------------
  class rv_stream_collector extends uvm_subscriber #(std_rv_item #(rv_pkt_t));
    `uvm_component_utils(rv_stream_collector)

    std_rv_item #(rv_pkt_t) items[$];

    // Function: new
    //
    // Constructs `rv_stream_collector`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: write
    //
    // Executes `write`.
    virtual function void write(std_rv_item #(rv_pkt_t) t);
      std_rv_item #(rv_pkt_t) copy_h;
      copy_h = std_rv_item#(rv_pkt_t)::type_id::create("copy_h");
      copy_h.copy(t);
      items.push_back(copy_h);
    endfunction : write

    // Function: clear
    //
    // Executes `clear`.
    function void clear();
      items.delete();
    endfunction : clear
  endclass : rv_stream_collector

  //----------------------------------------------------------------------------
  // Class: rv_burst_seq
  //
  // std_rv unit testbench reference class `rv_burst_seq`.
  //----------------------------------------------------------------------------
  class rv_burst_seq extends uvm_sequence #(std_rv_item #(rv_pkt_t));
    `uvm_object_utils(rv_burst_seq)

    int unsigned num_beats       = 32'd16;
    bit [7:0]    base_id         = 8'h00;
    int unsigned explicit_every  = 32'd0;
    int unsigned explicit_bubble = 32'd0;

    // Function: new
    //
    // Constructs `rv_burst_seq`.
    function new(string name = "rv_burst_seq");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Executes `body`.
    virtual task body();
      for (int unsigned i = 0; i < num_beats; i++) begin
        std_rv_item #(rv_pkt_t) req_it;
        req_it = std_rv_item#(rv_pkt_t)::type_id::create($sformatf("it_%0d", i));
        start_item(req_it);
        req_it.payload.pkt_id = base_id + 8'(i);
        req_it.payload.qos    = 2'(i & 32'h3);
        req_it.payload.addr   = 32'h4000_0000 + (i * 32'h40);
        req_it.payload.data   = 16'hA500 ^ 16'(i * 32'd17);
        if ((explicit_every > 32'd0) && ((i % explicit_every) == 32'd0)) begin
          req_it.pre_bubbles = explicit_bubble;
        end else begin
          req_it.pre_bubbles = 32'd0;
        end
        finish_item(req_it);
      end
    endtask : body
  endclass : rv_burst_seq

  //----------------------------------------------------------------------------
  // Class: std_rv_test
  //
  // std_rv unit testbench reference class `std_rv_test`.
  //----------------------------------------------------------------------------
  class std_rv_test extends uvm_test;
    `uvm_component_utils(std_rv_test)

    std_rv_cfg #(rv_pkt_t)   m_src_cfg;
    std_rv_cfg #(rv_pkt_t)   m_mid_cfg;
    std_rv_cfg #(rv_pkt_t)   m_dst_cfg;
    std_rv_cfg #(rv_pkt_t)   m_err_cfg;

    std_rv_agent #(rv_pkt_t) m_src_agt;
    std_rv_agent #(rv_pkt_t) m_mid_agt;
    std_rv_agent #(rv_pkt_t) m_dst_agt;
    std_rv_agent #(rv_pkt_t) m_err_agt;

    rv_stream_collector      m_src_col;
    rv_stream_collector      m_mid_col;
    rv_stream_collector      m_dst_col;
    rv_err_catcher           m_catcher;

    // Function: new
    //
    // Constructs `std_rv_test`.
    function new(string name = "std_rv_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction : new

    // Function: check_cond
    //
    // Executes `check_cond`.
    function void check_cond(bit cond, string msg);
      if (!cond) begin
        `uvm_fatal("STD_RV_TEST", msg)
      end
    endfunction : check_cond

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);

      m_src_cfg                   = std_rv_cfg#(rv_pkt_t)::create_source("m_src_cfg", src_if);
      m_src_cfg.ping_heartbeat_en = 1'b1;

      m_mid_cfg                   = std_rv_cfg#(rv_pkt_t)::create_passive("m_mid_cfg", mid_if);

      m_dst_cfg                   = std_rv_cfg#(rv_pkt_t)::create_sink("m_dst_cfg", dst_if);
      m_dst_cfg.ping_heartbeat_en = 1'b1;

      m_err_cfg                   = std_rv_cfg#(rv_pkt_t)::create_passive("m_err_cfg", err_if);
      m_err_cfg.max_stall_cycles  = 32'd4;
      m_err_cfg.checks_en         = 1'b1;

      uvm_config_db #(std_rv_cfg #(rv_pkt_t))::set(this, "m_src_agt", STD_RV_CFG_FIELD, m_src_cfg);
      uvm_config_db #(std_rv_cfg #(rv_pkt_t))::set(this, "m_mid_agt", STD_RV_CFG_FIELD, m_mid_cfg);
      uvm_config_db #(std_rv_cfg #(rv_pkt_t))::set(this, "m_dst_agt", STD_RV_CFG_FIELD, m_dst_cfg);
      uvm_config_db #(std_rv_cfg #(rv_pkt_t))::set(this, "m_err_agt", STD_RV_CFG_FIELD, m_err_cfg);

      m_src_agt = std_rv_agent#(rv_pkt_t)::type_id::create("m_src_agt", this);
      m_mid_agt = std_rv_agent#(rv_pkt_t)::type_id::create("m_mid_agt", this);
      m_dst_agt = std_rv_agent#(rv_pkt_t)::type_id::create("m_dst_agt", this);
      m_err_agt = std_rv_agent#(rv_pkt_t)::type_id::create("m_err_agt", this);

      m_src_col = rv_stream_collector::type_id::create("m_src_col", this);
      m_mid_col = rv_stream_collector::type_id::create("m_mid_col", this);
      m_dst_col = rv_stream_collector::type_id::create("m_dst_col", this);

      m_catcher = rv_err_catcher::type_id::create("m_catcher");
      uvm_report_cb::add(null, m_catcher);
    endfunction : build_phase

    // Function: connect_phase
    //
    // UVM `connect_phase` hook.
    virtual function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      m_src_agt.ap.connect(m_src_col.analysis_export);
      m_mid_agt.ap.connect(m_mid_col.analysis_export);
      m_dst_agt.ap.connect(m_dst_col.analysis_export);
    endfunction : connect_phase

    // Function: verify_item_methods
    //
    // Executes `verify_item_methods`.
    function void verify_item_methods();
      std_rv_item #(rv_pkt_t) a;
      std_rv_item #(rv_pkt_t) b;
      a              = std_rv_item#(rv_pkt_t)::type_id::create("a");
      b              = std_rv_item#(rv_pkt_t)::type_id::create("b");
      a.payload      = '{pkt_id: 8'h5A, qos: 2'd3, addr: 32'hDEAD_BEEF, data: 16'h1234};
      a.pre_bubbles  = 32'd2;
      a.stall_cycles = 32'd5;
      a.accept_cycle = 64'd42;
      b.copy(a);
      check_cond(a.compare(b), "copied std_rv_item must compare equal");
      check_cond((b.pre_bubbles == 32'd2) && (b.stall_cycles == 32'd5) && (b.accept_cycle == 64'd42),
                 "do_copy must preserve timing metadata");
      b.accept_cycle = 64'd99;
      b.stall_cycles = 32'd0;
      check_cond(a.compare(b), "do_compare must match equal payloads across pipeline latency");
      b.payload.data = 16'hFFFF;
      check_cond(!a.compare(b), "do_compare must detect payload mismatch");
      check_cond(a.convert2string().len() > 0, "item convert2string must be non-empty");
      check_cond(m_src_cfg.convert2string().len() > 0, "cfg convert2string must be non-empty");
    endfunction : verify_item_methods

    // Task: drain_pipeline
    //
    // Executes `drain_pipeline`.
    task drain_pipeline(int unsigned expected_beats, int unsigned timeout_cycles = 32'd200);
      int unsigned waited = 32'd0;
      while ((m_dst_col.items.size() < expected_beats) && (waited < timeout_cycles)) begin
        @(posedge clk);
        waited++;
      end
      check_cond(m_src_col.items.size() == expected_beats,
                 $sformatf("src expected %0d beats, got %0d", expected_beats, m_src_col.items.size()));
      check_cond(m_mid_col.items.size() == expected_beats,
                 $sformatf("mid expected %0d beats, got %0d", expected_beats, m_mid_col.items.size()));
      check_cond(m_dst_col.items.size() == expected_beats,
                 $sformatf("dst expected %0d beats, got %0d", expected_beats, m_dst_col.items.size()));
      for (int i = 0; i < expected_beats; i++) begin
        check_cond(m_src_col.items[i].compare(m_mid_col.items[i]),
                   $sformatf("stage0 mismatch at beat %0d", i));
        check_cond(m_src_col.items[i].compare(m_dst_col.items[i]),
                   $sformatf("stage1 mismatch at beat %0d", i));
        check_cond(m_mid_col.items[i].accept_cycle > m_src_col.items[i].accept_cycle,
                   $sformatf("stage0 non-causal accept_cycle at beat %0d", i));
        check_cond(m_dst_col.items[i].accept_cycle > m_mid_col.items[i].accept_cycle,
                   $sformatf("stage1 non-causal accept_cycle at beat %0d", i));
      end
    endtask : drain_pipeline

    // Task: run_burst
    //
    // Executes `run_burst`.
    task run_burst(
      int unsigned num_beats,
      bit [7:0]    base_id,
      int unsigned explicit_every  = 32'd0,
      int unsigned explicit_bubble = 32'd0
    );
      rv_burst_seq seq;
      seq                 = rv_burst_seq::type_id::create("seq");
      seq.num_beats       = num_beats;
      seq.base_id         = base_id;
      seq.explicit_every  = explicit_every;
      seq.explicit_bubble = explicit_bubble;
      seq.start(m_src_agt.get_sequencer());
    endtask : run_burst

    // Task: verify_negative_checks
    //
    // Executes `verify_negative_checks`.
    task verify_negative_checks();
      rv_pkt_t pkt_a;
      rv_pkt_t pkt_b;
      pkt_a = '{pkt_id: 8'hE1, qos: 2'd1, addr: 32'h1000_0000, data: 16'hCAFE};
      pkt_b = '{pkt_id: 8'hE2, qos: 2'd2, addr: 32'h2000_0000, data: 16'hBEEF};

      m_catcher.arm        = 1'b1;
      m_catcher.expect_id  = "STD_RV_STABLE";
      m_catcher.caught_cnt = 0;
      @(posedge clk);
      err_if.valid <= 1'b1;
      err_if.ready <= 1'b0;
      err_if.data  <= pkt_a;
      @(posedge clk);
      err_if.valid <= 1'b0;
      repeat (2) @(posedge clk);
      check_cond(m_catcher.caught_cnt == 1,
                 $sformatf("Expected 1 STD_RV_STABLE on valid drop, got %0d", m_catcher.caught_cnt));

      m_catcher.caught_cnt = 0;
      @(posedge clk);
      err_if.valid <= 1'b1;
      err_if.ready <= 1'b0;
      err_if.data  <= pkt_a;
      @(posedge clk);
      err_if.data  <= pkt_b;
      @(posedge clk);
      err_if.ready <= 1'b1;
      @(posedge clk);
      err_if.valid <= 1'b0;
      err_if.ready <= 1'b0;
      @(posedge clk);
      check_cond(m_catcher.caught_cnt == 1,
                 $sformatf("Expected 1 STD_RV_STABLE on data mutation, got %0d", m_catcher.caught_cnt));
      m_catcher.arm = 1'b0;

      m_catcher.arm        = 1'b1;
      m_catcher.expect_id  = "STD_RV_MAX_STALL";
      m_catcher.caught_cnt = 0;
      @(posedge clk);
      err_if.valid <= 1'b1;
      err_if.ready <= 1'b0;
      err_if.data  <= pkt_a;
      repeat (6) @(posedge clk);
      err_if.ready <= 1'b1;
      @(posedge clk);
      err_if.valid <= 1'b0;
      err_if.ready <= 1'b0;
      @(posedge clk);
      check_cond(m_catcher.caught_cnt == 1,
                 $sformatf("Expected 1 STD_RV_MAX_STALL on >4 stall cycles, got %0d", m_catcher.caught_cnt));
      m_catcher.arm = 1'b0;

      m_catcher.arm        = 1'b1;
      m_catcher.expect_id  = "STD_RV_X";
      m_catcher.caught_cnt = 0;
      @(posedge clk);
      err_if.valid <= 1'b0;
      err_if.ready <= 1'b0;
      err_if.data  <= 'x;
      m_err_agt.get_monitor().set_x_inject(1'b0, 1'b0, 1'b1);
      repeat (2) @(posedge clk);
      m_err_agt.get_monitor().set_x_inject(1'b0, 1'b0, 1'b0);
      check_cond(m_catcher.caught_cnt == 0, "X on data while valid==0 must not trigger STD_RV_X");

      err_if.data  <= pkt_a;
      err_if.valid <= 1'bx;
      m_err_agt.get_monitor().set_x_inject(1'b1, 1'b0, 1'b0);
      @(posedge clk);
      @(negedge clk);
      err_if.valid <= 1'b0;
      m_err_agt.get_monitor().set_x_inject(1'b0, 1'b0, 1'b0);
      @(posedge clk);
      @(negedge clk);
      check_cond(m_catcher.caught_cnt == 1, "X on valid must trigger STD_RV_X");

      err_if.ready <= 1'bx;
      m_err_agt.get_monitor().set_x_inject(1'b0, 1'b1, 1'b0);
      @(posedge clk);
      @(negedge clk);
      err_if.ready <= 1'b0;
      m_err_agt.get_monitor().set_x_inject(1'b0, 1'b0, 1'b0);
      @(posedge clk);
      @(negedge clk);
      check_cond(m_catcher.caught_cnt == 2, "X on ready must trigger STD_RV_X");

      err_if.valid <= 1'b1;
      err_if.ready <= 1'b1;
      err_if.data  <= 'x;
      m_err_agt.get_monitor().set_x_inject(1'b0, 1'b0, 1'b1);
      @(posedge clk);
      @(negedge clk);
      err_if.valid <= 1'b0;
      err_if.ready <= 1'b0;
      err_if.data  <= '0;
      m_err_agt.get_monitor().set_x_inject(1'b0, 1'b0, 1'b0);
      repeat (2) @(posedge clk);
      @(negedge clk);
      check_cond(m_catcher.caught_cnt == 3, "X on data while valid==1 must trigger STD_RV_X");
      m_catcher.arm = 1'b0;
    endtask : verify_negative_checks

    // Task: run_phase
    //
    // UVM `run_phase` hook.
    virtual task run_phase(uvm_phase phase);
      uvm_component hb_comps[$];
      int unsigned  post_rst_beats;

      phase.raise_objection(this, "std_rv verification");

      err_if.valid <= 1'b0;
      err_if.ready <= 1'b0;
      err_if.data  <= '0;

      verify_item_methods();

      rst_n <= 1'b0;
      repeat (3) @(posedge clk);
      check_cond(src_if.valid === 1'b0, "src_if.valid must be 0 during initial reset");
      check_cond(dst_if.ready === 1'b0, "dst_if.ready must be 0 during initial reset");
      rst_n <= 1'b1;
      @(posedge clk);

      hb_comps.push_back(m_src_agt.get_monitor());
      hb_comps.push_back(m_dst_agt.get_monitor());
      std_uvm_heartbeat::configure(300ns, this, hb_comps, UVM_ANY_ACTIVE);
      std_uvm_heartbeat::start_monitor(phase, this);

      m_src_cfg.bubble_mode = STD_RV_ZERO_GAP;
      m_dst_cfg.ready_mode  = STD_RV_ALWAYS_READY;
      run_burst(32'd24, 8'h10);
      drain_pipeline(32'd24);
      check_cond(std_uvm_heartbeat::get_ping_count() >= 64'd48,
                 "heartbeat must record pings from both src and dst monitors");

      m_src_cfg.bubble_mode    = STD_RV_RANDOM_GAP;
      m_src_cfg.min_gap        = 32'd0;
      m_src_cfg.max_gap        = 32'd3;
      m_dst_cfg.ready_mode     = STD_RV_RANDOM_READY;
      m_dst_cfg.ready_high_pct = 32'd45;
      run_burst(32'd32, 8'h30, 32'd8, 32'd3);
      drain_pipeline(32'd56);

      m_src_cfg.bubble_mode  = STD_RV_BURST_STALL;
      m_src_cfg.stall_period = 32'd4;
      m_src_cfg.stall_len    = 32'd3;
      m_dst_cfg.ready_mode   = STD_RV_PERIODIC_STALL;
      m_dst_cfg.stall_period = 32'd3;
      m_dst_cfg.stall_len    = 32'd2;
      run_burst(32'd24, 8'h60);
      drain_pipeline(32'd80);

      m_src_cfg.bubble_mode  = STD_RV_ZERO_GAP;
      m_dst_cfg.ready_mode   = STD_RV_LONG_STALL;
      m_dst_cfg.stall_len    = 32'd10;
      m_dst_cfg.stall_period = 32'd4;
      run_burst(32'd20, 8'h80);
      drain_pipeline(32'd100, 32'd400);

      check_cond(m_src_agt.get_monitor().get_stall_cycle_count() > 64'd0,
                 "upstream src monitor must observe backpressure stalls from full 2-stage skid pipe");
      check_cond(m_mid_agt.get_monitor().get_stall_cycle_count() > 64'd0,
                 "inter-stage mid monitor must observe backpressure stalls");
      check_cond(m_dst_agt.get_monitor().get_stall_cycle_count() > 64'd0,
                 "downstream dst monitor must observe sink backpressure stalls");
      check_cond(m_dst_agt.get_monitor().get_max_stall_seen() >= 32'd8,
                 "dst monitor peak stall must reflect LONG_STALL window");

      m_src_col.clear();
      m_mid_col.clear();
      m_dst_col.clear();
      m_src_cfg.bubble_mode  = STD_RV_ZERO_GAP;
      m_dst_cfg.ready_mode   = STD_RV_LONG_STALL;
      m_dst_cfg.stall_len    = 32'd60;
      m_dst_cfg.stall_period = 32'd2;

      fork
        begin
          run_burst(32'd10, 8'hA0);
        end
        begin
          int unsigned wait_stall = 32'd0;
          while (!((src_if.valid === 1'b1) && (src_if.ready === 1'b0)) &&
                 (wait_stall < 32'd40)) begin
            @(posedge clk);
            wait_stall++;
          end
          check_cond((src_if.valid === 1'b1) && (src_if.ready === 1'b0),
                     "expected upstream stall before asserting warm mid-stream reset");
          rst_n <= 1'b0;
          repeat (2) @(posedge clk);
          check_cond(src_if.valid === 1'b0, "src_if.valid must clear to 0 during warm reset");
          check_cond(dst_if.ready === 1'b0, "dst_if.ready must clear to 0 during warm reset");
          m_src_col.clear();
          m_mid_col.clear();
          m_dst_col.clear();
          m_dst_cfg.ready_mode     = STD_RV_RANDOM_READY;
          m_dst_cfg.ready_high_pct = 32'd75;
          repeat (2) @(posedge clk);
          rst_n <= 1'b1;
        end
      join

      check_cond(m_src_agt.m_src_drv.get_reset_aborts() >= 64'd1,
                 "source driver must record at least 1 mid-burst reset abort without hanging sequencer");
      check_cond(m_src_agt.get_monitor().get_reset_count() == 64'd2,
                 "monitor must count initial + warm reset episodes (2)");

      post_rst_beats = m_src_col.items.size() + 32'd16;
      run_burst(32'd16, 8'hC0);
      drain_pipeline(post_rst_beats, 32'd300);

      std_uvm_heartbeat::stop();
      verify_negative_checks();

      `uvm_info("STD_RV_SUMMARY",
        $sformatf("Verified 2-stage skid pipe: src_transfers=%0d dst_transfers=%0d max_stall=%0d hb_pings=%0d aborts=%0d",
          m_src_agt.get_monitor().get_transfer_count(),
          m_dst_agt.get_monitor().get_transfer_count(),
          m_dst_agt.get_monitor().get_max_stall_seen(),
          std_uvm_heartbeat::get_ping_count(),
          m_src_agt.m_src_drv.get_reset_aborts()),
        UVM_LOW)

      phase.drop_objection(this, "std_rv verification complete");
    endtask : run_phase

    // Function: final_phase
    //
    // UVM `final_phase` hook.
    virtual function void final_phase(uvm_phase phase);
      uvm_report_server srv = uvm_report_server::get_server();
      super.final_phase(phase);
      if ((srv.get_severity_count(UVM_ERROR) == 0) &&
          (srv.get_severity_count(UVM_FATAL) == 0)) begin
        `uvm_info("STD_RV_TEST", "UVM TEST PASSED", UVM_NONE)
      end else begin
        `uvm_fatal("STD_RV_TEST", "UVM TEST FAILED")
      end
    endfunction : final_phase
  endclass : std_rv_test

  initial begin
    run_test();
  end
endmodule : tb_top
