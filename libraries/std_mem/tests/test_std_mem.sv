//------------------------------------------------------------------------------
// File: test_std_mem.sv
// Description: Verilator + UVM 2020.3.1 verification suite for std_mem_pkg and
//              std_sram_if covering sparse 64-bit std_mem_model, synthesizable
//              1RW (1-cycle) and 1R1W (2-cycle WRITE_FIRST) RTL SRAM macros,
//              2RW READ_FIRST hazards, and all six protocol/data fault checks.
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//----------------------------------------------------------------------------
// Module: rtl_sram_1rw
//
// std_mem unit testbench module `rtl_sram_1rw`.
//----------------------------------------------------------------------------
module rtl_sram_1rw #(
  parameter int unsigned ADDR_W = 32'd8,
  parameter int unsigned DATA_W = 32'd64,
  parameter int unsigned STRB_W = (DATA_W / 32'd8)
) (
  input  logic              clk,
  input  logic              rst_n,
  input  logic              a_en,
  input  logic              a_we,
  input  logic [ADDR_W-1:0] a_addr,
  input  logic [DATA_W-1:0] a_wdata,
  input  logic [STRB_W-1:0] a_wstrb,
  output logic [DATA_W-1:0] a_rdata
);
  timeunit 1ns;
  timeprecision 1ps;

  logic [DATA_W-1:0] mem [0:(1 << ADDR_W)-1];

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      a_rdata <= '0;
    end else if (a_en) begin
      if (a_we) begin
        for (int unsigned b = 32'd0; b < STRB_W; b++) begin
          if (a_wstrb[b]) begin
            mem[a_addr][(b * 32'd8) +: 32'd8] <= a_wdata[(b * 32'd8) +: 32'd8];
          end
        end
      end else begin
        a_rdata <= mem[a_addr];
      end
    end
  end
endmodule : rtl_sram_1rw

//----------------------------------------------------------------------------
// Module: rtl_sram_1r1w_pipe2
//
// std_mem unit testbench module `rtl_sram_1r1w_pipe2`.
//----------------------------------------------------------------------------
module rtl_sram_1r1w_pipe2 #(
  parameter int unsigned ADDR_W = 32'd8,
  parameter int unsigned DATA_W = 32'd64,
  parameter int unsigned STRB_W = (DATA_W / 32'd8)
) (
  input  logic              clk,
  input  logic              rst_n,
  input  logic              a_en,
  input  logic              a_we,
  input  logic [ADDR_W-1:0] a_addr,
  input  logic [DATA_W-1:0] a_wdata,
  input  logic [STRB_W-1:0] a_wstrb,
  input  logic              b_en,
  input  logic [ADDR_W-1:0] b_addr,
  output logic [DATA_W-1:0] b_rdata
);
  timeunit 1ns;
  timeprecision 1ps;

  logic [DATA_W-1:0] mem [0:(1 << ADDR_W)-1];
  logic [DATA_W-1:0] b_rd_mux;
  logic              s1_valid_q;
  logic [DATA_W-1:0] s1_rdata_q;

  always_comb begin
    b_rd_mux = mem[b_addr];
    if (a_en && a_we && (a_addr == b_addr)) begin
      for (int unsigned b = 32'd0; b < STRB_W; b++) begin
        if (a_wstrb[b]) begin
          b_rd_mux[(b * 32'd8) +: 32'd8] = a_wdata[(b * 32'd8) +: 32'd8];
        end
      end
    end
  end

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      s1_valid_q <= 1'b0;
      s1_rdata_q <= '0;
      b_rdata    <= '0;
    end else begin
      if (a_en && a_we) begin
        for (int unsigned b = 32'd0; b < STRB_W; b++) begin
          if (a_wstrb[b]) begin
            mem[a_addr][(b * 32'd8) +: 32'd8] <= a_wdata[(b * 32'd8) +: 32'd8];
          end
        end
      end
      s1_valid_q <= b_en;
      if (b_en) begin
        s1_rdata_q <= b_rd_mux;
      end
      if (s1_valid_q) begin
        b_rdata <= s1_rdata_q;
      end
    end
  end
endmodule : rtl_sram_1r1w_pipe2

//----------------------------------------------------------------------------
// Module: tb_top
//
// std_mem unit testbench module `tb_top`.
//----------------------------------------------------------------------------
module tb_top;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_mem_pkg::*;

  localparam int unsigned AW = 32'd8;
  localparam int unsigned DW = 32'd64;
  localparam int unsigned SW = 32'd8;

  logic          clk         = 1'b0;
  logic          rst_n       = 1'b0;

  logic          sp_en       = 1'b0;
  logic          sp_we       = 1'b0;
  logic [AW-1:0] sp_addr     = '0;
  logic [DW-1:0] sp_wdata    = '0;
  logic [SW-1:0] sp_wstrb    = '0;
  logic [DW-1:0] sp_rdata;

  logic          dp_a_en     = 1'b0;
  logic          dp_a_we     = 1'b0;
  logic [AW-1:0] dp_a_addr   = '0;
  logic [DW-1:0] dp_a_wdata  = '0;
  logic [SW-1:0] dp_a_wstrb  = '0;
  logic          dp_b_en     = 1'b0;
  logic [AW-1:0] dp_b_addr   = '0;
  logic [DW-1:0] dp_b_rdata;

  logic          flt_a_en    = 1'b0;
  logic          flt_a_we    = 1'b0;
  logic [AW-1:0] flt_a_addr  = '0;
  logic [DW-1:0] flt_a_wdata = '0;
  logic [SW-1:0] flt_a_wstrb = '0;
  logic [DW-1:0] flt_a_rdata = '0;
  logic          flt_b_en    = 1'b0;
  logic          flt_b_we    = 1'b0;
  logic [AW-1:0] flt_b_addr  = '0;
  logic [DW-1:0] flt_b_wdata = '0;
  logic [SW-1:0] flt_b_wstrb = '0;
  logic [DW-1:0] flt_b_rdata = '0;

  always #5ns clk = ~clk;

  rtl_sram_1rw #(.ADDR_W(AW), .DATA_W(DW)) u_sram_1rw (
    .clk     (clk),
    .rst_n   (rst_n),
    .a_en    (sp_en),
    .a_we    (sp_we),
    .a_addr  (sp_addr),
    .a_wdata (sp_wdata),
    .a_wstrb (sp_wstrb),
    .a_rdata (sp_rdata)
  );

  rtl_sram_1r1w_pipe2 #(.ADDR_W(AW), .DATA_W(DW)) u_sram_1r1w (
    .clk     (clk),
    .rst_n   (rst_n),
    .a_en    (dp_a_en),
    .a_we    (dp_a_we),
    .a_addr  (dp_a_addr),
    .a_wdata (dp_a_wdata),
    .a_wstrb (dp_a_wstrb),
    .b_en    (dp_b_en),
    .b_addr  (dp_b_addr),
    .b_rdata (dp_b_rdata)
  );

  std_sram_if #(.ADDR_W(AW), .DATA_W(DW), .STRB_W(SW)) u_1rw_if  (.clk(clk), .rst_n(rst_n));
  std_sram_if #(.ADDR_W(AW), .DATA_W(DW), .STRB_W(SW)) u_1r1w_if (.clk(clk), .rst_n(rst_n));
  std_sram_if #(.ADDR_W(AW), .DATA_W(DW), .STRB_W(SW)) u_flt_if  (.clk(clk), .rst_n(rst_n));

  assign u_1rw_if.a_en    = sp_en;
  assign u_1rw_if.a_we    = sp_we;
  assign u_1rw_if.a_addr  = sp_addr;
  assign u_1rw_if.a_wdata = sp_wdata;
  assign u_1rw_if.a_wstrb = sp_wstrb;
  assign u_1rw_if.a_rdata = sp_rdata;
  assign u_1rw_if.b_en    = 1'b0;
  assign u_1rw_if.b_we    = 1'b0;
  assign u_1rw_if.b_addr  = '0;
  assign u_1rw_if.b_wdata = '0;
  assign u_1rw_if.b_wstrb = '0;
  assign u_1rw_if.b_rdata = '0;

  assign u_1r1w_if.a_en    = dp_a_en;
  assign u_1r1w_if.a_we    = dp_a_we;
  assign u_1r1w_if.a_addr  = dp_a_addr;
  assign u_1r1w_if.a_wdata = dp_a_wdata;
  assign u_1r1w_if.a_wstrb = dp_a_wstrb;
  assign u_1r1w_if.a_rdata = '0;
  assign u_1r1w_if.b_en    = dp_b_en;
  assign u_1r1w_if.b_we    = 1'b0;
  assign u_1r1w_if.b_addr  = dp_b_addr;
  assign u_1r1w_if.b_wdata = '0;
  assign u_1r1w_if.b_wstrb = '0;
  assign u_1r1w_if.b_rdata = dp_b_rdata;

  assign u_flt_if.a_en    = flt_a_en;
  assign u_flt_if.a_we    = flt_a_we;
  assign u_flt_if.a_addr  = flt_a_addr;
  assign u_flt_if.a_wdata = flt_a_wdata;
  assign u_flt_if.a_wstrb = flt_a_wstrb;
  assign u_flt_if.a_rdata = flt_a_rdata;
  assign u_flt_if.b_en    = flt_b_en;
  assign u_flt_if.b_we    = flt_b_we;
  assign u_flt_if.b_addr  = flt_b_addr;
  assign u_flt_if.b_wdata = flt_b_wdata;
  assign u_flt_if.b_wstrb = flt_b_wstrb;
  assign u_flt_if.b_rdata = flt_b_rdata;

  //----------------------------------------------------------------------------
  // Class: mem_err_catcher
  //
  // std_mem unit testbench reference class `mem_err_catcher`.
  //----------------------------------------------------------------------------
  class mem_err_catcher extends uvm_report_catcher;
    `uvm_object_utils(mem_err_catcher)

    bit    arm        = 1'b0;
    string expect_id  = "";
    int    caught_cnt = 0;

    // Function: new
    //
    // Constructs `mem_err_catcher`.
    function new(string name = "mem_err_catcher");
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
  endclass : mem_err_catcher

  //----------------------------------------------------------------------------
  // Class: mem_item_sub
  //
  // std_mem unit testbench reference class `mem_item_sub`.
  //----------------------------------------------------------------------------
  class mem_item_sub extends uvm_subscriber #(std_mem_item #(AW, DW, SW));
    `uvm_component_utils(mem_item_sub)

    std_mem_item #(AW, DW, SW) items[$];

    // Function: new
    //
    // Constructs `mem_item_sub`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: write
    //
    // Executes `write`.
    virtual function void write(std_mem_item #(AW, DW, SW) t);
      std_mem_item #(AW, DW, SW) cloned;
      cloned = std_mem_item#(AW, DW, SW)::type_id::create("cloned");
      cloned.do_copy(t);
      items.push_back(cloned);
    endfunction : write
  endclass : mem_item_sub

  //----------------------------------------------------------------------------
  // Class: std_mem_test
  //
  // std_mem unit testbench reference class `std_mem_test`.
  //----------------------------------------------------------------------------
  class std_mem_test extends uvm_test;
    `uvm_component_utils(std_mem_test)

    std_sram_monitor #(AW, DW, SW) mon_1rw;
    std_sram_monitor #(AW, DW, SW) mon_1r1w;
    std_sram_monitor #(AW, DW, SW) mon_flt;
    mem_item_sub                   sub_1rw;
    mem_err_catcher                catcher;

    // Function: new
    //
    // Constructs `std_mem_test`.
    function new(string name = "std_mem_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction : new

    // Function: check_cond
    //
    // Executes `check_cond`.
    function void check_cond(bit cond, string msg);
      if (!cond) begin
        `uvm_fatal("STD_MEM_TEST", msg)
      end
    endfunction : check_cond

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      mon_1rw  = std_sram_monitor#(AW, DW, SW)::type_id::create("mon_1rw", this);
      mon_1r1w = std_sram_monitor#(AW, DW, SW)::type_id::create("mon_1r1w", this);
      mon_flt  = std_sram_monitor#(AW, DW, SW)::type_id::create("mon_flt", this);
      sub_1rw  = mem_item_sub::type_id::create("sub_1rw", this);

      mon_1rw.set_vif(u_1rw_if);
      mon_1rw.set_sram_type(STD_SRAM_1RW);
      mon_1rw.set_read_latency(32'd1);

      mon_1r1w.set_vif(u_1r1w_if);
      mon_1r1w.set_sram_type(STD_SRAM_1R1W);
      mon_1r1w.set_hazard_policy(STD_SRAM_WRITE_FIRST);
      mon_1r1w.set_read_latency(32'd2);

      mon_flt.set_vif(u_flt_if);
      mon_flt.set_enabled(1'b0);

      catcher = mem_err_catcher::type_id::create("catcher");
      uvm_report_cb::add(null, catcher);
    endfunction : build_phase

    // Function: connect_phase
    //
    // UVM `connect_phase` hook.
    virtual function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      mon_1rw.ap.connect(sub_1rw.analysis_export);
    endfunction : connect_phase

    // Function: verify_sparse_mem_model
    //
    // Executes `verify_sparse_mem_model`.
    function void verify_sparse_mem_model();
      std_mem_model #(DW, SW) mem_a;
      std_mem_model #(DW, SW) mem_b;
      logic [DW-1:0]          rdata;
      logic [DW-1:0]          seed_ref;
      logic [SW-1:0]          vmask;
      bit                     psn;
      longint unsigned        hi_addr0;
      longint unsigned        hi_addr1;

      hi_addr0 = 64'hDEAD_BEEF_1000_0000;
      hi_addr1 = 64'hCAFE_BABE_FFFF_FFF8;

      mem_a = std_mem_model#(DW, SW)::type_id::create("mem_a");
      mem_b = std_mem_model#(DW, SW)::type_id::create("mem_b");

      mem_a.read(hi_addr0, rdata, vmask, psn);
      check_cond((vmask == 8'h00) && (rdata == 64'h0) && !psn,
                 "Unwritten INIT_UNINIT read must return valid_mask=0 and poison=0");

      mem_a.write(hi_addr0, 64'h0000_0000_5566_7788, 8'h0F, 1'b0);
      mem_a.read(hi_addr0, rdata, vmask, psn);
      check_cond((vmask == 8'h0F) && (rdata == 64'h0000_0000_5566_7788),
                 "Partial lower-half write must set valid_mask=8'h0F");

      mem_a.set_init_policy(STD_MEM_INIT_SEED, 64'h1234_5678_9ABC_DEF0);
      mem_a.read(hi_addr1, seed_ref, vmask, psn);
      check_cond((vmask == 8'hFF) && (seed_ref != 64'h0),
                 "INIT_SEED unwritten read must synthesize non-zero hashed data");

      mem_a.read(hi_addr0, rdata, vmask, psn);
      check_cond(rdata[31:0] == 32'h5566_7788,
                 "INIT_SEED must preserve written lower 32-bit lanes");

      mem_a.write(hi_addr0, 64'h1122_3344_0000_0000, 8'hF0, 1'b1);
      check_cond(mem_a.is_poisoned(hi_addr0),
                 "Write with poison=1 must mark hi_addr0 poisoned");
      mem_a.read(hi_addr0, rdata, vmask, psn);
      check_cond((rdata == 64'h1122_3344_5566_7788) && psn,
                 "Merged upper+lower strobes must yield full 64-bit word and poison=1");

      mem_a.set_poison(hi_addr0, 1'b0);
      check_cond(!mem_a.is_poisoned(hi_addr0),
                 "set_poison(0) must clear poison attribute");

      mem_a.write(hi_addr1, 64'hA5A5_5A5A_F0F0_0F0F, 8'hFF, 1'b0);
      check_cond(mem_a.num_allocated_words() == 32'd2,
                 "Sparse model must report exactly 2 allocated words");

      mem_a.dump_memh("build/mem_dump.hex");
      mem_b.load_memh("build/mem_dump.hex");
      check_cond(mem_b.num_allocated_words() == 32'd2,
                 "load_memh must restore 2 sparse words from build/mem_dump.hex");
      mem_b.read(hi_addr0, rdata, vmask, psn);
      check_cond((rdata == 64'h1122_3344_5566_7788) && (vmask == 8'hFF),
                 "Roundtrip load_memh must match hi_addr0 64-bit payload");
      mem_b.read(hi_addr1, rdata, vmask, psn);
      check_cond(rdata == 64'hA5A5_5A5A_F0F0_0F0F,
                 "Roundtrip load_memh must match hi_addr1 64-bit payload");

      mem_b.reset();
      check_cond(mem_b.num_allocated_words() == 32'd0,
                 "reset() must clear all allocated sparse words");
    endfunction : verify_sparse_mem_model

    // Task: verify_rtl_1rw_sram
    //
    // Executes `verify_rtl_1rw_sram`.
    task verify_rtl_1rw_sram();
      std_sram_stat_t            st;
      std_mem_item #(AW, DW, SW) cmp_item;

      sp_en    <= 1'b1;
      sp_we    <= 1'b1;
      sp_addr  <= 8'h10;
      sp_wdata <= 64'hDEAD_BEEF_CAFE_BABE;
      sp_wstrb <= 8'hFF;
      @(posedge clk);

      sp_addr  <= 8'h10;
      sp_wdata <= 64'h0000_0000_1234_5678;
      sp_wstrb <= 8'h0F;
      @(posedge clk);

      sp_addr  <= 8'h24;
      sp_wdata <= 64'hFEED_FACE_8765_4321;
      sp_wstrb <= 8'hFF;
      @(posedge clk);
      @(negedge clk); // Ensure mon_1rw commits write before marking poison (IEEE 1800 §4.7)

      mon_1rw.get_mem_model().set_poison(64'h24, 1'b1);

      sp_we    <= 1'b0;
      sp_addr  <= 8'h10;
      sp_wstrb <= 8'h00;
      @(posedge clk);

      sp_addr  <= 8'h24;
      @(posedge clk);

      sp_en    <= 1'b0;
      repeat (2) @(posedge clk);

      st = mon_1rw.get_stats();
      check_cond(mon_1rw.get_error_count() == 32'd0,
                 "1RW RTL SRAM must pass with 0 monitor errors");
      check_cond((st.writes == 64'd3) && (st.reads == 64'd2) && (st.poison_reads == 64'd1),
                 "1RW telemetry must record 3 writes, 2 reads, and 1 poison read");
      check_cond(sub_1rw.items.size() == 5,
                 "Subscriber must capture 3 write items and 2 retired read items");

      cmp_item = std_mem_item#(AW, DW, SW)::type_id::create("cmp_item");
      cmp_item.do_copy(sub_1rw.items[3]);
      check_cond(cmp_item.compare(sub_1rw.items[3]),
                 "std_mem_item do_copy and do_compare must match");
      check_cond(cmp_item.data == 64'hDEAD_BEEF_1234_5678,
                 "1RW byte-merged read item must carry 64'hDEAD_BEEF_1234_5678");
      check_cond(sub_1rw.items[4].is_poison,
                 "1RW read of poisoned address 0x24 must propagate is_poison=1");
      check_cond(cmp_item.convert2string() != "",
                 "std_mem_item convert2string must return non-empty diagnostic text");
    endtask : verify_rtl_1rw_sram

    // Task: verify_rtl_1r1w_pipe2_and_reset
    //
    // Executes `verify_rtl_1r1w_pipe2_and_reset`.
    task verify_rtl_1r1w_pipe2_and_reset();
      std_sram_stat_t st;

      dp_a_en    <= 1'b1;
      dp_a_we    <= 1'b1;
      dp_a_addr  <= 8'h30;
      dp_a_wdata <= 64'h1111_2222_3333_4444;
      dp_a_wstrb <= 8'hFF;
      @(posedge clk);

      dp_a_addr  <= 8'h31;
      dp_a_wdata <= 64'hAAAA_BBBB_CCCC_DDDD;
      dp_a_wstrb <= 8'hFF;
      @(posedge clk);

      dp_a_en    <= 1'b1;
      dp_a_we    <= 1'b1;
      dp_a_addr  <= 8'h30;
      dp_a_wdata <= 64'h9999_8888_0000_0000;
      dp_a_wstrb <= 8'hF0;
      dp_b_en    <= 1'b1;
      dp_b_addr  <= 8'h30;
      @(posedge clk);

      dp_a_en    <= 1'b0;
      dp_a_we    <= 1'b0;
      dp_b_en    <= 1'b1;
      dp_b_addr  <= 8'h31;
      @(posedge clk);

      dp_b_en    <= 1'b0;
      repeat (3) @(posedge clk);

      st = mon_1r1w.get_stats();
      check_cond(mon_1r1w.get_error_count() == 32'd0,
                 "1R1W 2-cycle WRITE_FIRST SRAM must match monitor with 0 errors");
      check_cond((st.writes == 64'd3) && (st.reads == 64'd2) && (st.hazards_seen == 64'd1),
                 "1R1W telemetry must record 3 writes, 2 reads, and 1 WRITE_FIRST hazard");

      dp_b_en   <= 1'b1;
      dp_b_addr <= 8'h30;
      @(posedge clk);
      dp_b_en   <= 1'b0;
      rst_n     <= 1'b0;
      repeat (2) @(posedge clk);
      rst_n     <= 1'b1;
      repeat (3) @(posedge clk);
      check_cond((mon_1r1w.get_reset_count() == 32'd2) &&
                 (mon_1r1w.get_error_count() == 32'd0),
                 "Mid-pipeline reset must flush pending 2-cycle read with 0 errors");
    endtask : verify_rtl_1r1w_pipe2_and_reset

    // Task: verify_2rw_read_first
    //
    // Executes `verify_2rw_read_first`.
    task verify_2rw_read_first();
      mon_flt.get_mem_model().reset();
      mon_flt.set_sram_type(STD_SRAM_2RW);
      mon_flt.set_hazard_policy(STD_SRAM_READ_FIRST);
      mon_flt.set_read_latency(32'd1);
      mon_flt.set_enabled(1'b1);

      flt_a_en    <= 1'b1;
      flt_a_we    <= 1'b1;
      flt_a_addr  <= 8'h40;
      flt_a_wdata <= 64'h0000_0000_BEEF_CAFE;
      flt_a_wstrb <= 8'h0F;
      flt_b_en    <= 1'b1;
      flt_b_we    <= 1'b1;
      flt_b_addr  <= 8'h40;
      flt_b_wdata <= 64'hFACE_B00C_0000_0000;
      flt_b_wstrb <= 8'hF0;
      @(posedge clk);

      flt_a_en    <= 1'b1;
      flt_a_we    <= 1'b0;
      flt_a_addr  <= 8'h40;
      flt_b_en    <= 1'b1;
      flt_b_we    <= 1'b1;
      flt_b_addr  <= 8'h40;
      flt_b_wdata <= 64'hFFFF_FFFF_FFFF_FFFF;
      flt_b_wstrb <= 8'hFF;
      @(posedge clk);

      flt_a_en    <= 1'b0;
      flt_b_en    <= 1'b0;
      flt_a_rdata <= 64'hFACE_B00C_BEEF_CAFE;
      @(posedge clk);

      check_cond(mon_flt.get_error_count() == 32'd0,
                 "2RW disjoint-strobe dual write + READ_FIRST hazard must pass cleanly");
      mon_flt.set_enabled(1'b0);
    endtask : verify_2rw_read_first

    // Task: verify_negative_fault_checks
    //
    // Executes `verify_negative_fault_checks`.
    task verify_negative_fault_checks();
      mon_flt.get_mem_model().reset();
      mon_flt.set_sram_type(STD_SRAM_1RW);
      mon_flt.set_hazard_policy(STD_SRAM_HAZARD_ERROR);
      mon_flt.set_read_latency(32'd1);
      mon_flt.set_check_uninit_read(1'b1);
      mon_flt.set_enabled(1'b1);

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_SRAM_CTRL_X";
      catcher.caught_cnt = 0;
      mon_flt.set_x_inject(1'b1);
      @(posedge clk);
      mon_flt.set_x_inject(1'b0);
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "Fault check must catch exactly 1 STD_SRAM_CTRL_X error");
      catcher.arm = 1'b0;

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_SRAM_PORT_ROLE";
      catcher.caught_cnt = 0;
      flt_b_en <= 1'b1;
      flt_b_we <= 1'b0;
      @(posedge clk);
      flt_b_en <= 1'b0;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "1RW Port B activation must catch 1 STD_SRAM_PORT_ROLE error");
      catcher.arm = 1'b0;

      mon_flt.set_sram_type(STD_SRAM_1R1W);
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_SRAM_PORT_ROLE";
      catcher.caught_cnt = 0;
      flt_a_en <= 1'b1;
      flt_a_we <= 1'b0;
      flt_b_en <= 1'b1;
      flt_b_we <= 1'b1;
      @(posedge clk);
      flt_a_en <= 1'b0;
      flt_b_en <= 1'b0;
      flt_b_we <= 1'b0;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 2,
                 "1R1W inverted Port A/B directions must catch 2 STD_SRAM_PORT_ROLE errors");
      catcher.arm = 1'b0;

      mon_flt.set_sram_type(STD_SRAM_2RW);
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_SRAM_WW_COLLISION";
      catcher.caught_cnt = 0;
      flt_a_en    <= 1'b1;
      flt_a_we    <= 1'b1;
      flt_a_addr  <= 8'h55;
      flt_a_wstrb <= 8'h0F;
      flt_b_en    <= 1'b1;
      flt_b_we    <= 1'b1;
      flt_b_addr  <= 8'h55;
      flt_b_wstrb <= 8'h08;
      @(posedge clk);
      flt_a_en <= 1'b0;
      flt_b_en <= 1'b0;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "Overlapping 2RW write strobes must catch 1 STD_SRAM_WW_COLLISION error");
      catcher.arm = 1'b0;

      mon_flt.set_hazard_policy(STD_SRAM_HAZARD_ERROR);
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_SRAM_RW_HAZARD";
      catcher.caught_cnt = 0;
      flt_a_en    <= 1'b1;
      flt_a_we    <= 1'b1;
      flt_a_addr  <= 8'h66;
      flt_a_wdata <= 64'hCAFE_CAFE_CAFE_CAFE;
      flt_a_wstrb <= 8'hFF;
      flt_b_en    <= 1'b1;
      flt_b_we    <= 1'b0;
      flt_b_addr  <= 8'h66;
      @(posedge clk);
      flt_a_en <= 1'b0;
      flt_b_en <= 1'b0;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "Same-address R+W under HAZARD_ERROR must catch 1 STD_SRAM_RW_HAZARD error");
      catcher.arm = 1'b0;

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_SRAM_UNINIT_RD";
      catcher.caught_cnt = 0;
      flt_a_en   <= 1'b1;
      flt_a_we   <= 1'b0;
      flt_a_addr <= 8'h77;
      @(posedge clk);
      flt_a_en   <= 1'b0;
      repeat (2) @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "Reading unwritten word must catch 1 STD_SRAM_UNINIT_RD error");
      catcher.arm = 1'b0;

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_SRAM_DATA_MISMATCH";
      catcher.caught_cnt = 0;
      flt_a_en    <= 1'b1;
      flt_a_we    <= 1'b0;
      flt_a_addr  <= 8'h66;
      @(posedge clk);
      flt_a_en    <= 1'b0;
      flt_a_rdata <= 64'hBAD0_DA7A_BAD0_DA7A;
      @(posedge clk);
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "Corrupted rdata must catch 1 STD_SRAM_DATA_MISMATCH error");
      catcher.arm = 1'b0;

      mon_flt.set_enabled(1'b0);
    endtask : verify_negative_fault_checks

    // Task: run_phase
    //
    // UVM `run_phase` hook.
    virtual task run_phase(uvm_phase phase);
      phase.raise_objection(this, "std_mem verification");
      rst_n <= 1'b0;
      repeat (2) @(posedge clk);
      rst_n <= 1'b1;
      @(posedge clk);

      verify_sparse_mem_model();
      verify_rtl_1rw_sram();
      verify_rtl_1r1w_pipe2_and_reset();
      verify_2rw_read_first();
      verify_negative_fault_checks();

      phase.drop_objection(this, "std_mem verification complete");
    endtask : run_phase

    // Function: final_phase
    //
    // UVM `final_phase` hook.
    virtual function void final_phase(uvm_phase phase);
      uvm_report_server srv = uvm_report_server::get_server();
      super.final_phase(phase);
      if ((srv.get_severity_count(UVM_ERROR) == 0) &&
          (srv.get_severity_count(UVM_FATAL) == 0)) begin
        `uvm_info("STD_MEM_TEST", "UVM TEST PASSED", UVM_NONE)
      end else begin
        `uvm_fatal("STD_MEM_TEST", "UVM TEST FAILED")
      end
    endfunction : final_phase
  endclass : std_mem_test

  initial begin
    run_test();
  end
endmodule : tb_top
