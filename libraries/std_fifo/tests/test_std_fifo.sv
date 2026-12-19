//------------------------------------------------------------------------------
// File: test_std_fifo.sv
// Description: Verilator + UVM 2020.3.1 verification suite for std_fifo_pkg and
//              std_fifo_if across synthesizable FWFT (with cut-through empty
//              bypass) and registered-read synchronous RTL FIFOs, plus negative
//              protocol and data fault injection.
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//----------------------------------------------------------------------------
// Module: rtl_fwft_fifo
//
// std_fifo unit testbench module `rtl_fwft_fifo`.
//----------------------------------------------------------------------------
module rtl_fwft_fifo #(
  parameter type         T         = logic [31:0],
  parameter int unsigned DEPTH     = 32'd8,
  parameter int unsigned AFULL_TH  = 32'd6,
  parameter int unsigned AEMPTY_TH = 32'd2,
  parameter int unsigned CNT_W     = $clog2(DEPTH + 1)
) (
  input  logic             clk,
  input  logic             rst_n,
  input  logic             push,
  input  T                 push_data,
  input  logic             pop,
  output T                 pop_data,
  output logic             full,
  output logic             empty,
  output logic             almost_full,
  output logic             almost_empty,
  output logic [CNT_W-1:0] count
);
  timeunit 1ns;
  timeprecision 1ps;

  localparam int unsigned PTR_W = (DEPTH > 32'd1) ? $clog2(DEPTH) : 32'd1;

  T                 mem[0:DEPTH-1];
  logic [PTR_W-1:0] wr_ptr_q;
  logic [PTR_W-1:0] rd_ptr_q;
  logic [CNT_W-1:0] count_q;
  logic             bypass_xfer;
  logic             mem_wr_en;
  logic             mem_rd_en;

  assign count        = count_q;
  assign full         = (count_q == CNT_W'(DEPTH));
  assign empty        = (count_q == '0);
  assign almost_full  = (count_q >= CNT_W'(AFULL_TH));
  assign almost_empty = (count_q <= CNT_W'(AEMPTY_TH));

  assign bypass_xfer  = empty && push && pop;
  assign mem_wr_en    = push && !bypass_xfer && (!full || pop);
  assign mem_rd_en    = pop && !empty;
  assign pop_data     = empty ? push_data : mem[rd_ptr_q];

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      wr_ptr_q <= '0;
      rd_ptr_q <= '0;
      count_q  <= '0;
    end else begin
      if (mem_wr_en) begin
        mem[wr_ptr_q] <= push_data;
        wr_ptr_q      <= (wr_ptr_q == PTR_W'(DEPTH - 32'd1)) ? '0 : (wr_ptr_q + 1'b1);
      end
      if (mem_rd_en) begin
        rd_ptr_q <= (rd_ptr_q == PTR_W'(DEPTH - 32'd1)) ? '0 : (rd_ptr_q + 1'b1);
      end
      case ({mem_wr_en, mem_rd_en})
        2'b10:   count_q <= count_q + 1'b1;
        2'b01:   count_q <= count_q - 1'b1;
        default: count_q <= count_q;
      endcase
    end
  end
endmodule : rtl_fwft_fifo

//----------------------------------------------------------------------------
// Module: rtl_reg_fifo
//
// std_fifo unit testbench module `rtl_reg_fifo`.
//----------------------------------------------------------------------------
module rtl_reg_fifo #(
  parameter type         T         = logic [31:0],
  parameter int unsigned DEPTH     = 32'd8,
  parameter int unsigned AFULL_TH  = 32'd6,
  parameter int unsigned AEMPTY_TH = 32'd2,
  parameter int unsigned CNT_W     = $clog2(DEPTH + 1)
) (
  input  logic             clk,
  input  logic             rst_n,
  input  logic             push,
  input  T                 push_data,
  input  logic             pop,
  output T                 pop_data,
  output logic             full,
  output logic             empty,
  output logic             almost_full,
  output logic             almost_empty,
  output logic [CNT_W-1:0] count
);
  timeunit 1ns;
  timeprecision 1ps;

  localparam int unsigned PTR_W = (DEPTH > 32'd1) ? $clog2(DEPTH) : 32'd1;

  T                 mem[0:DEPTH-1];
  T                 pop_data_q;
  logic [PTR_W-1:0] wr_ptr_q;
  logic [PTR_W-1:0] rd_ptr_q;
  logic [CNT_W-1:0] count_q;
  logic             mem_wr_en;
  logic             mem_rd_en;

  assign count        = count_q;
  assign full         = (count_q == CNT_W'(DEPTH));
  assign empty        = (count_q == '0);
  assign almost_full  = (count_q >= CNT_W'(AFULL_TH));
  assign almost_empty = (count_q <= CNT_W'(AEMPTY_TH));
  assign pop_data     = pop_data_q;

  assign mem_wr_en    = push && (!full || pop);
  assign mem_rd_en    = pop && !empty;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      wr_ptr_q   <= '0;
      rd_ptr_q   <= '0;
      count_q    <= '0;
      pop_data_q <= '0;
    end else begin
      if (mem_wr_en) begin
        mem[wr_ptr_q] <= push_data;
        wr_ptr_q      <= (wr_ptr_q == PTR_W'(DEPTH - 32'd1)) ? '0 : (wr_ptr_q + 1'b1);
      end
      if (mem_rd_en) begin
        pop_data_q <= mem[rd_ptr_q];
        rd_ptr_q   <= (rd_ptr_q == PTR_W'(DEPTH - 32'd1)) ? '0 : (rd_ptr_q + 1'b1);
      end
      case ({mem_wr_en, mem_rd_en})
        2'b10:   count_q <= count_q + 1'b1;
        2'b01:   count_q <= count_q - 1'b1;
        default: count_q <= count_q;
      endcase
    end
  end
endmodule : rtl_reg_fifo

//----------------------------------------------------------------------------
// Module: tb_top
//
// std_fifo unit testbench module `tb_top`.
//----------------------------------------------------------------------------
module tb_top;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_fifo_pkg::*;

  localparam int unsigned DEPTH = 32'd8;
  localparam int unsigned CNT_W = $clog2(DEPTH + 1);

  logic              clk                 = 1'b0;
  logic              rst_n               = 1'b0;

  logic              fwft_push           = 1'b0;
  logic [31:0]       fwft_wdata          = 32'h0;
  logic              fwft_pop            = 1'b0;
  logic [31:0]       fwft_rdata;
  logic              fwft_full;
  logic              fwft_empty;
  logic              fwft_afull;
  logic              fwft_aempty;
  logic [CNT_W-1:0]  fwft_count;

  logic              reg_push            = 1'b0;
  logic [31:0]       reg_wdata           = 32'h0;
  logic              reg_pop             = 1'b0;
  logic [31:0]       reg_rdata;
  logic              reg_full;
  logic              reg_empty;
  logic              reg_afull;
  logic              reg_aempty;
  logic [CNT_W-1:0]  reg_count;

  logic              flt_fwft_push       = 1'b0;
  logic [31:0]       flt_fwft_wdata      = 32'h0;
  logic              flt_fwft_pop        = 1'b0;
  logic [31:0]       flt_fwft_rdata;
  logic              flt_fwft_full;
  logic              flt_fwft_empty;
  logic              flt_fwft_afull;
  logic              flt_fwft_aempty;
  logic [CNT_W-1:0]  flt_fwft_count;
  logic [31:0]       flt_fwft_rdata_xor  = 32'h0;
  logic              flt_fwft_afull_xor  = 1'b0;
  logic [CNT_W-1:0]  flt_fwft_count_xor  = '0;

  logic              flt_reg_push        = 1'b0;
  logic [31:0]       flt_reg_wdata       = 32'h0;
  logic              flt_reg_pop         = 1'b0;
  logic [31:0]       flt_reg_rdata;
  logic              flt_reg_full;
  logic              flt_reg_empty;
  logic              flt_reg_afull;
  logic              flt_reg_aempty;
  logic [CNT_W-1:0]  flt_reg_count;
  logic [31:0]       flt_reg_rdata_xor   = 32'h0;

  always #5ns clk = ~clk;

  rtl_fwft_fifo #(.T(logic [31:0]), .DEPTH(DEPTH)) u_fwft (
    .clk          (clk),
    .rst_n        (rst_n),
    .push         (fwft_push),
    .push_data    (fwft_wdata),
    .pop          (fwft_pop),
    .pop_data     (fwft_rdata),
    .full         (fwft_full),
    .empty        (fwft_empty),
    .almost_full  (fwft_afull),
    .almost_empty (fwft_aempty),
    .count        (fwft_count)
  );

  rtl_reg_fifo #(.T(logic [31:0]), .DEPTH(DEPTH)) u_reg (
    .clk          (clk),
    .rst_n        (rst_n),
    .push         (reg_push),
    .push_data    (reg_wdata),
    .pop          (reg_pop),
    .pop_data     (reg_rdata),
    .full         (reg_full),
    .empty        (reg_empty),
    .almost_full  (reg_afull),
    .almost_empty (reg_aempty),
    .count        (reg_count)
  );

  rtl_fwft_fifo #(.T(logic [31:0]), .DEPTH(DEPTH)) u_flt_fwft (
    .clk          (clk),
    .rst_n        (rst_n),
    .push         (flt_fwft_push),
    .push_data    (flt_fwft_wdata),
    .pop          (flt_fwft_pop),
    .pop_data     (flt_fwft_rdata),
    .full         (flt_fwft_full),
    .empty        (flt_fwft_empty),
    .almost_full  (flt_fwft_afull),
    .almost_empty (flt_fwft_aempty),
    .count        (flt_fwft_count)
  );

  rtl_reg_fifo #(.T(logic [31:0]), .DEPTH(DEPTH)) u_flt_reg (
    .clk          (clk),
    .rst_n        (rst_n),
    .push         (flt_reg_push),
    .push_data    (flt_reg_wdata),
    .pop          (flt_reg_pop),
    .pop_data     (flt_reg_rdata),
    .full         (flt_reg_full),
    .empty        (flt_reg_empty),
    .almost_full  (flt_reg_afull),
    .almost_empty (flt_reg_aempty),
    .count        (flt_reg_count)
  );

  std_fifo_if #(.T(logic [31:0]), .DEPTH(DEPTH)) u_fwft_if     (.clk(clk), .rst_n(rst_n));
  std_fifo_if #(.T(logic [31:0]), .DEPTH(DEPTH)) u_reg_if      (.clk(clk), .rst_n(rst_n));
  std_fifo_if #(.T(logic [31:0]), .DEPTH(DEPTH)) u_flt_fwft_if (.clk(clk), .rst_n(rst_n));
  std_fifo_if #(.T(logic [31:0]), .DEPTH(DEPTH)) u_flt_reg_if  (.clk(clk), .rst_n(rst_n));

  assign u_fwft_if.push             = fwft_push;
  assign u_fwft_if.push_data        = fwft_wdata;
  assign u_fwft_if.pop              = fwft_pop;
  assign u_fwft_if.pop_data         = fwft_rdata;
  assign u_fwft_if.full             = fwft_full;
  assign u_fwft_if.empty            = fwft_empty;
  assign u_fwft_if.almost_full      = fwft_afull;
  assign u_fwft_if.almost_empty     = fwft_aempty;
  assign u_fwft_if.count            = fwft_count;

  assign u_reg_if.push              = reg_push;
  assign u_reg_if.push_data         = reg_wdata;
  assign u_reg_if.pop               = reg_pop;
  assign u_reg_if.pop_data          = reg_rdata;
  assign u_reg_if.full              = reg_full;
  assign u_reg_if.empty             = reg_empty;
  assign u_reg_if.almost_full       = reg_afull;
  assign u_reg_if.almost_empty      = reg_aempty;
  assign u_reg_if.count             = reg_count;

  assign u_flt_fwft_if.push         = flt_fwft_push;
  assign u_flt_fwft_if.push_data    = flt_fwft_wdata;
  assign u_flt_fwft_if.pop          = flt_fwft_pop;
  assign u_flt_fwft_if.pop_data     = flt_fwft_rdata ^ flt_fwft_rdata_xor;
  assign u_flt_fwft_if.full         = flt_fwft_full;
  assign u_flt_fwft_if.empty        = flt_fwft_empty;
  assign u_flt_fwft_if.almost_full  = flt_fwft_afull ^ flt_fwft_afull_xor;
  assign u_flt_fwft_if.almost_empty = flt_fwft_aempty;
  assign u_flt_fwft_if.count        = flt_fwft_count ^ flt_fwft_count_xor;

  assign u_flt_reg_if.push          = flt_reg_push;
  assign u_flt_reg_if.push_data     = flt_reg_wdata;
  assign u_flt_reg_if.pop           = flt_reg_pop;
  assign u_flt_reg_if.pop_data      = flt_reg_rdata ^ flt_reg_rdata_xor;
  assign u_flt_reg_if.full          = flt_reg_full;
  assign u_flt_reg_if.empty         = flt_reg_empty;
  assign u_flt_reg_if.almost_full   = flt_reg_afull;
  assign u_flt_reg_if.almost_empty  = flt_reg_aempty;
  assign u_flt_reg_if.count         = flt_reg_count;

  //----------------------------------------------------------------------------
  // Class: fifo_err_catcher
  //
  // std_fifo unit testbench reference class `fifo_err_catcher`.
  //----------------------------------------------------------------------------
  class fifo_err_catcher extends uvm_report_catcher;
    `uvm_object_utils(fifo_err_catcher)

    bit    arm        = 1'b0;
    string expect_id  = "";
    int    caught_cnt = 0;

    // Function: new
    //
    // Constructs `fifo_err_catcher`.
    function new(string name = "fifo_err_catcher");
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
  endclass : fifo_err_catcher

  //----------------------------------------------------------------------------
  // Class: fifo_item_sub
  //
  // std_fifo unit testbench reference class `fifo_item_sub`.
  //----------------------------------------------------------------------------
  class fifo_item_sub extends uvm_subscriber #(std_fifo_item #(logic [31:0]));
    `uvm_component_utils(fifo_item_sub)

    std_fifo_item #(logic [31:0]) items[$];

    // Function: new
    //
    // Constructs `fifo_item_sub`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: write
    //
    // Executes `write`.
    virtual function void write(std_fifo_item #(logic [31:0]) t);
      std_fifo_item #(logic [31:0]) cloned;
      cloned = std_fifo_item#(logic [31:0])::type_id::create("cloned");
      cloned.do_copy(t);
      items.push_back(cloned);
    endfunction : write
  endclass : fifo_item_sub

  //----------------------------------------------------------------------------
  // Class: std_fifo_test
  //
  // std_fifo unit testbench reference class `std_fifo_test`.
  //----------------------------------------------------------------------------
  class std_fifo_test extends uvm_test;
    `uvm_component_utils(std_fifo_test)

    typedef std_fifo_monitor #(logic [31:0], DEPTH) mon_t;

    mon_t            fwft_mon;
    mon_t            reg_mon;
    mon_t            flt_fwft_mon;
    mon_t            flt_reg_mon;
    fifo_item_sub    fwft_sub;
    fifo_item_sub    reg_sub;
    fifo_err_catcher catcher;

    // Function: new
    //
    // Constructs `std_fifo_test`.
    function new(string name = "std_fifo_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction : new

    // Function: check_cond
    //
    // Executes `check_cond`.
    function void check_cond(bit cond, string msg);
      if (!cond) begin
        `uvm_fatal("STD_FIFO_TEST", msg)
      end
    endfunction : check_cond

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);

      fwft_mon     = mon_t::type_id::create("fwft_mon", this);
      reg_mon      = mon_t::type_id::create("reg_mon", this);
      flt_fwft_mon = mon_t::type_id::create("flt_fwft_mon", this);
      flt_reg_mon  = mon_t::type_id::create("flt_reg_mon", this);
      fwft_sub     = fifo_item_sub::type_id::create("fwft_sub", this);
      reg_sub      = fifo_item_sub::type_id::create("reg_sub", this);

      fwft_mon.set_vif(u_fwft_if);
      fwft_mon.set_mode(STD_FIFO_FWFT);
      fwft_mon.set_allow_full_push_pop(1'b1);
      fwft_mon.set_allow_empty_bypass(1'b1);
      fwft_mon.set_check_count(1'b1);
      fwft_mon.set_watermarks(1'b1, 32'd6, 32'd2);
      fwft_mon.set_check_eot_empty(1'b1);

      reg_mon.set_vif(u_reg_if);
      reg_mon.set_mode(STD_FIFO_REGISTERED);
      reg_mon.set_allow_full_push_pop(1'b1);
      reg_mon.set_allow_empty_bypass(1'b0);
      reg_mon.set_check_count(1'b1);
      reg_mon.set_watermarks(1'b1, 32'd6, 32'd2);
      reg_mon.set_check_eot_empty(1'b1);

      flt_fwft_mon.set_vif(u_flt_fwft_if);
      flt_fwft_mon.set_mode(STD_FIFO_FWFT);
      flt_fwft_mon.set_allow_full_push_pop(1'b1);
      flt_fwft_mon.set_allow_empty_bypass(1'b1);
      flt_fwft_mon.set_check_count(1'b1);
      flt_fwft_mon.set_watermarks(1'b1, 32'd6, 32'd2);
      flt_fwft_mon.set_check_eot_empty(1'b1);
      flt_fwft_mon.set_enabled(1'b0);

      flt_reg_mon.set_vif(u_flt_reg_if);
      flt_reg_mon.set_mode(STD_FIFO_REGISTERED);
      flt_reg_mon.set_allow_full_push_pop(1'b1);
      flt_reg_mon.set_allow_empty_bypass(1'b0);
      flt_reg_mon.set_check_count(1'b1);
      flt_reg_mon.set_watermarks(1'b1, 32'd6, 32'd2);
      flt_reg_mon.set_check_eot_empty(1'b0);
      flt_reg_mon.set_enabled(1'b0);

      catcher = fifo_err_catcher::type_id::create("catcher");
      uvm_report_cb::add(null, catcher);
    endfunction : build_phase

    // Function: connect_phase
    //
    // UVM `connect_phase` hook.
    virtual function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      fwft_mon.ap.connect(fwft_sub.analysis_export);
      reg_mon.ap.connect(reg_sub.analysis_export);
    endfunction : connect_phase

    // Task: verify_fill_full_push_pop_and_drain
    //
    // Executes `verify_fill_full_push_pop_and_drain`.
    task verify_fill_full_push_pop_and_drain();
      std_fifo_item #(logic [31:0]) cmp_item;

      for (int unsigned i = 32'd0; i < DEPTH; i++) begin
        fwft_push  <= 1'b1;
        fwft_wdata <= 32'h1000_0000 + i;
        fwft_pop   <= 1'b0;
        reg_push   <= 1'b1;
        reg_wdata  <= 32'h2000_0000 + i;
        reg_pop    <= 1'b0;
        @(posedge clk);
      end

      fwft_push <= 1'b0;
      reg_push  <= 1'b0;
      repeat (2) @(posedge clk);

      for (int unsigned i = 32'd0; i < DEPTH; i++) begin
        fwft_push  <= 1'b1;
        fwft_wdata <= 32'h1000_0100 + i;
        fwft_pop   <= 1'b1;
        reg_push   <= 1'b1;
        reg_wdata  <= 32'h2000_0100 + i;
        reg_pop    <= 1'b1;
        @(posedge clk);
      end

      for (int unsigned i = 32'd0; i < DEPTH; i++) begin
        fwft_push <= 1'b0;
        fwft_pop  <= 1'b1;
        reg_push  <= 1'b0;
        reg_pop   <= 1'b1;
        @(posedge clk);
      end

      fwft_pop <= 1'b0;
      reg_pop  <= 1'b0;
      repeat (2) @(posedge clk);

      check_cond(fwft_sub.items.size() == 16,
                 "FWFT subscriber must observe 16 popped items after fill + full_pp + drain");
      check_cond(reg_sub.items.size() == 16,
                 "Registered subscriber must observe 16 popped items after fill + full_pp + drain");
      check_cond(fwft_sub.items[0].data == 32'h1000_0000,
                 "FWFT head item must match first pushed payload");
      check_cond(fwft_sub.items[15].data == 32'h1000_0107,
                 "FWFT tail item must match last simultaneous full push+pop payload");
      check_cond(reg_sub.items[0].data == 32'h2000_0000,
                 "Registered head item must match first pushed payload");
      check_cond(reg_sub.items[15].data == 32'h2000_0107,
                 "Registered tail item must match last simultaneous full push+pop payload");

      cmp_item = std_fifo_item#(logic [31:0])::type_id::create("cmp_item");
      cmp_item.do_copy(fwft_sub.items[0]);
      check_cond(cmp_item.compare(fwft_sub.items[0]),
                 "std_fifo_item do_copy and do_compare must match");
      check_cond(cmp_item.convert2string() != "",
                 "std_fifo_item convert2string must produce non-empty string");
    endtask : verify_fill_full_push_pop_and_drain

    // Task: verify_empty_bypass_and_wrap
    //
    // Executes `verify_empty_bypass_and_wrap`.
    task verify_empty_bypass_and_wrap();
      std_fifo_stat_t fwft_st;
      std_fifo_stat_t reg_st;
      int             base_idx;

      base_idx = fwft_sub.items.size();
      for (int unsigned i = 32'd0; i < 32'd4; i++) begin
        fwft_push  <= 1'b1;
        fwft_wdata <= 32'hB79A_0000 + i;
        fwft_pop   <= 1'b1;
        @(posedge clk);
      end
      fwft_push <= 1'b0;
      fwft_pop  <= 1'b0;
      @(posedge clk);

      for (int i = 0; i < 4; i++) begin
        check_cond(fwft_sub.items[base_idx + i].was_bypass == 1'b1,
                   "Empty cut-through transfer must set was_bypass=1");
        check_cond(fwft_sub.items[base_idx + i].residency_cycles == 32'd0,
                   "Empty cut-through transfer must record residency_cycles=0");
        check_cond(fwft_sub.items[base_idx + i].data == (32'hB79A_0000 + std_fifo_u32_t'(i)),
                   "Empty cut-through transfer must deliver push_data combinationally");
      end

      for (int unsigned blk = 32'd0; blk < 32'd14; blk++) begin
        for (int unsigned k = 32'd0; k < 32'd5; k++) begin
          logic [31:0] v;
          v          = 32'h3000_0000 + (blk * 32'd16) + k;
          fwft_push  <= 1'b1;
          fwft_wdata <= v;
          fwft_pop   <= 1'b0;
          reg_push   <= 1'b1;
          reg_wdata  <= v ^ 32'h5A5A_0000;
          reg_pop    <= 1'b0;
          @(posedge clk);
        end
        for (int unsigned k = 32'd0; k < 32'd5; k++) begin
          fwft_push <= 1'b0;
          fwft_pop  <= 1'b1;
          reg_push  <= 1'b0;
          reg_pop   <= 1'b1;
          @(posedge clk);
        end
      end

      fwft_pop <= 1'b0;
      reg_pop  <= 1'b0;
      repeat (2) @(posedge clk);

      fwft_st = fwft_mon.get_stats();
      reg_st  = reg_mon.get_stats();
      check_cond(fwft_st.pushes >= 64'd90, "FWFT FIFO must record > 64 pushes");
      check_cond(reg_st.pushes  >= 64'd86, "Registered FIFO must record > 64 pushes");
      check_cond(fwft_st.wrap_hits >= 64'd20, "FWFT FIFO must wrap pointers multiple times");
      check_cond(reg_st.wrap_hits  >= 64'd20, "Registered FIFO must wrap pointers multiple times");
      check_cond(fwft_st.empty_bypass_hits == 64'd4, "FWFT FIFO must record 4 empty bypass hits");
      check_cond(fwft_st.sim_push_pop_full_hits == 64'd8,
                 "FWFT FIFO must record 8 simultaneous push+pop hits while full");
      check_cond(reg_st.sim_push_pop_full_hits == 64'd8,
                 "Registered FIFO must record 8 simultaneous push+pop hits while full");
    endtask : verify_empty_bypass_and_wrap

    // Task: verify_warm_reset_and_recovery
    //
    // Executes `verify_warm_reset_and_recovery`.
    task verify_warm_reset_and_recovery();
      for (int unsigned i = 32'd0; i < 32'd4; i++) begin
        fwft_push  <= 1'b1;
        fwft_wdata <= 32'hDEAD_0000 + i;
        fwft_pop   <= 1'b0;
        reg_push   <= 1'b1;
        reg_wdata  <= 32'hDEAD_1000 + i;
        reg_pop    <= 1'b0;
        @(posedge clk);
      end

      fwft_push <= 1'b0;
      reg_push  <= 1'b0;
      reg_pop   <= 1'b1;
      @(posedge clk);

      reg_pop <= 1'b0;
      rst_n   <= 1'b0;
      repeat (2) @(posedge clk);
      rst_n   <= 1'b1;
      @(posedge clk);

      check_cond(fwft_mon.get_reset_count() == 32'd2,
                 "Warm reset must increment fwft_mon reset_count to 2");
      check_cond(reg_mon.get_reset_count() == 32'd2,
                 "Warm reset must increment reg_mon reset_count to 2");
      check_cond(reg_mon.get_error_count() == 32'd0,
                 "Registered read canceled by synchronous reset must not report data mismatch");

      for (int unsigned i = 32'd0; i < 32'd3; i++) begin
        fwft_push  <= 1'b1;
        fwft_wdata <= 32'h7777_0000 + i;
        reg_push   <= 1'b1;
        reg_wdata  <= 32'h8888_0000 + i;
        @(posedge clk);
      end
      fwft_push <= 1'b0;
      reg_push  <= 1'b0;
      for (int unsigned i = 32'd0; i < 32'd3; i++) begin
        fwft_pop <= 1'b1;
        reg_pop  <= 1'b1;
        @(posedge clk);
      end
      fwft_pop <= 1'b0;
      reg_pop  <= 1'b0;
      repeat (2) @(posedge clk);

      check_cond(fwft_mon.get_error_count() == 32'd0,
                 "FWFT monitor must have 0 errors after post-reset recovery");
      check_cond(reg_mon.get_error_count() == 32'd0,
                 "Registered monitor must have 0 errors after post-reset recovery");
    endtask : verify_warm_reset_and_recovery

    // Task: verify_negative_faults
    //
    // Executes `verify_negative_faults`.
    task verify_negative_faults();
      flt_fwft_mon.set_enabled(1'b1);
      flt_reg_mon.set_enabled(1'b1);

      flt_fwft_mon.set_allow_empty_bypass(1'b0);
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_FIFO_UNDERFLOW";
      catcher.caught_cnt = 0;
      flt_fwft_pop       <= 1'b1;
      @(posedge clk);
      flt_fwft_pop       <= 1'b0;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1, "Must catch 1 STD_FIFO_UNDERFLOW error");
      catcher.arm = 1'b0;
      flt_fwft_mon.set_allow_empty_bypass(1'b1);

      for (int unsigned i = 32'd0; i < DEPTH; i++) begin
        flt_fwft_push  <= 1'b1;
        flt_fwft_wdata <= 32'hCAFE_0000 + i;
        @(posedge clk);
      end
      flt_fwft_push <= 1'b0;
      @(posedge clk);

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_FIFO_OVERFLOW";
      catcher.caught_cnt = 0;
      flt_fwft_push      <= 1'b1;
      flt_fwft_wdata     <= 32'hCAFE_FFFF;
      @(posedge clk);
      flt_fwft_push      <= 1'b0;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1, "Must catch 1 STD_FIFO_OVERFLOW error");
      catcher.arm = 1'b0;

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_FIFO_FLAG_MISMATCH";
      catcher.caught_cnt = 0;
      flt_fwft_count_xor <= CNT_W'(1);
      @(posedge clk);
      flt_fwft_count_xor <= '0;
      @(posedge clk);
      flt_fwft_afull_xor <= 1'b1;
      @(posedge clk);
      flt_fwft_afull_xor <= 1'b0;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 2,
                 "Must catch 2 STD_FIFO_FLAG_MISMATCH errors (count and watermark)");
      catcher.arm = 1'b0;

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_FIFO_DATA_MISMATCH";
      catcher.caught_cnt = 0;
      flt_fwft_pop       <= 1'b1;
      flt_fwft_rdata_xor <= 32'h0000_0001;
      @(posedge clk);
      flt_fwft_pop       <= 1'b0;
      flt_fwft_rdata_xor <= 32'h0;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "Must catch 1 STD_FIFO_DATA_MISMATCH error in STD_FIFO_FWFT mode");
      catcher.arm = 1'b0;

      flt_reg_push  <= 1'b1;
      flt_reg_wdata <= 32'hBEEF_5678;
      @(posedge clk);
      flt_reg_push  <= 1'b0;
      @(posedge clk);

      catcher.arm       = 1'b1;
      catcher.expect_id = "STD_FIFO_DATA_MISMATCH";
      catcher.caught_cnt = 0;
      flt_reg_pop       <= 1'b1;
      @(posedge clk);
      flt_reg_pop       <= 1'b0;
      flt_reg_rdata_xor <= 32'h0000_00FF;
      @(posedge clk);
      flt_reg_rdata_xor <= 32'h0;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "Must catch 1 STD_FIFO_DATA_MISMATCH error in STD_FIFO_REGISTERED mode");
      catcher.arm = 1'b0;
      flt_reg_mon.set_enabled(1'b0);

      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_FIFO_EOT_LEAK";
      catcher.caught_cnt = 0;
    endtask : verify_negative_faults

    // Task: run_phase
    //
    // UVM `run_phase` hook.
    virtual task run_phase(uvm_phase phase);
      phase.raise_objection(this, "std_fifo verification");
      rst_n <= 1'b0;
      repeat (2) @(posedge clk);
      rst_n <= 1'b1;
      @(posedge clk);

      verify_fill_full_push_pop_and_drain();
      verify_empty_bypass_and_wrap();
      verify_warm_reset_and_recovery();
      verify_negative_faults();

      phase.drop_objection(this, "std_fifo verification complete");
    endtask : run_phase

    // Function: final_phase
    //
    // UVM `final_phase` hook.
    virtual function void final_phase(uvm_phase phase);
      uvm_report_server srv = uvm_report_server::get_server();
      super.final_phase(phase);
      check_cond(catcher.caught_cnt == 1,
                 "check_phase must emit 1 STD_FIFO_EOT_LEAK error on un-drained flt_fwft_mon");
      check_cond(flt_fwft_mon.get_error_count() == 32'd6,
                 "flt_fwft_mon must record all 6 injected protocol/flag/data/leak errors");
      check_cond(flt_reg_mon.get_error_count() == 32'd1,
                 "flt_reg_mon must record 1 injected registered-read data error");
      if ((srv.get_severity_count(UVM_ERROR) == 0) &&
          (srv.get_severity_count(UVM_FATAL) == 0)) begin
        `uvm_info("STD_FIFO_TEST", "UVM TEST PASSED", UVM_NONE)
      end else begin
        `uvm_fatal("STD_FIFO_TEST", "UVM TEST FAILED")
      end
    endfunction : final_phase
  endclass : std_fifo_test

  initial begin
    run_test();
  end
endmodule : tb_top
