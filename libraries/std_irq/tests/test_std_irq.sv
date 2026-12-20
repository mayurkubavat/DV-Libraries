//------------------------------------------------------------------------------
// File: test_std_irq.sv
// Description: Verilator + UVM 2020.3.1 verification suite for std_irq_pkg and
//              std_irq_if across 16-vector mixed sticky/level RTL interrupt
//              controllers (level and MSI pulse modes), randomized ISR
//              responders, same-cycle hw_set + sw_w1c race bursts, and all 6
//              negative fault-injection checks.
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//----------------------------------------------------------------------------
// Module: rtl_irq_ctrl
//
// std_irq unit testbench module `rtl_irq_ctrl`.
//----------------------------------------------------------------------------
module rtl_irq_ctrl #(
  parameter int unsigned  N              = 32'd16,
  parameter logic [N-1:0] LEVEL_VEC_MASK = 16'hF000,
  parameter int unsigned  OUT_MODE       = 32'd0,
  parameter bit           BUG_W1C_RACE   = 1'b0
) (
  input  logic         clk,
  input  logic         rst_n,
  input  logic [N-1:0] hw_set,
  input  logic         sw_w1c_en,
  input  logic [N-1:0] sw_w1c_data,
  input  logic         sw_w1s_en,
  input  logic [N-1:0] sw_w1s_data,
  input  logic         sw_mask_wr_en,
  input  logic [N-1:0] sw_mask_wr_data,
  output logic [N-1:0] irq_mask,
  output logic [N-1:0] status,
  output logic [N-1:0] pending,
  output logic         irq_out
);
  timeunit 1ns;
  timeprecision 1ps;

  logic [N-1:0] sticky_q;
  logic [N-1:0] mask_q;
  logic [N-1:0] prev_pending_q;
  logic         irq_out_q;

  assign irq_mask = mask_q;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      sticky_q <= '0;
      mask_q   <= '0;
    end else begin
      if (sw_mask_wr_en) begin
        mask_q <= sw_mask_wr_data;
      end
      for (int unsigned i = 32'd0; i < N; i++) begin
        if (LEVEL_VEC_MASK[i] === 1'b1) begin
          sticky_q[i] <= 1'b0;
        end else begin
          logic set_i;
          logic clr_i;
          set_i = (hw_set[i] === 1'b1) ||
                  (sw_w1s_en && (sw_w1s_data[i] === 1'b1));
          clr_i = sw_w1c_en && (sw_w1c_data[i] === 1'b1);
          if (BUG_W1C_RACE) begin
            sticky_q[i] <= (sticky_q[i] | set_i) & ~clr_i;
          end else begin
            sticky_q[i] <= (sticky_q[i] & ~clr_i) | set_i;
          end
        end
      end
    end
  end

  always_comb begin
    for (int unsigned i = 32'd0; i < N; i++) begin
      status[i] = (LEVEL_VEC_MASK[i] === 1'b1) ? hw_set[i] : sticky_q[i];
    end
    pending = status & ~mask_q;
    if (OUT_MODE == 32'd2) begin
      irq_out = ((pending & ~prev_pending_q) != '0);
    end else if (OUT_MODE == 32'd1) begin
      irq_out = irq_out_q;
    end else begin
      irq_out = (pending != '0);
    end
  end

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      prev_pending_q <= '0;
      irq_out_q      <= 1'b0;
    end else begin
      prev_pending_q <= pending;
      irq_out_q      <= (pending != '0);
    end
  end
endmodule : rtl_irq_ctrl

//----------------------------------------------------------------------------
// Module: tb_top
//
// std_irq unit testbench module `tb_top`.
//----------------------------------------------------------------------------
module tb_top;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_irq_pkg::*;

  localparam int unsigned N_VEC = 32'd16;

  logic        clk              = 1'b0;
  logic        rst_n            = 1'b0;
  logic        race_bug_rst_n   = 1'b0;
  logic        flt_rst_n        = 1'b0;

  // --- Instance 1: 16-vector mixed sticky (0..11) + level (12..15), LEVEL_COMB
  logic [11:0] lvl_hw_sticky    = 12'h000;
  logic [3:0]  lvl_periph_set   = 4'h0;
  logic [3:0]  lvl_periph_clr   = 4'h0;
  logic [3:0]  lvl_periph_q     = 4'h0;
  logic [15:0] lvl_hw_set;
  logic        lvl_tb_w1c_en    = 1'b0;
  logic [15:0] lvl_tb_w1c_data  = 16'h0000;
  logic        lvl_isr_w1c_en   = 1'b0;
  logic [15:0] lvl_isr_w1c_data = 16'h0000;
  logic        lvl_sw_w1c_en;
  logic [15:0] lvl_sw_w1c_data;
  logic        lvl_sw_w1s_en    = 1'b0;
  logic [15:0] lvl_sw_w1s_data  = 16'h0000;
  logic        lvl_mask_wr_en   = 1'b0;
  logic [15:0] lvl_mask_wr_data = 16'h0000;
  logic [15:0] lvl_irq_mask;
  logic [15:0] lvl_status;
  logic [15:0] lvl_pending;
  logic        lvl_irq_out;
  bit          lvl_isr_en       = 1'b0;

  assign lvl_hw_set      = {lvl_periph_q, lvl_hw_sticky};
  assign lvl_sw_w1c_en   = lvl_isr_en ? lvl_isr_w1c_en   : lvl_tb_w1c_en;
  assign lvl_sw_w1c_data = lvl_isr_en ? lvl_isr_w1c_data : lvl_tb_w1c_data;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      lvl_periph_q <= 4'h0;
    end else begin
      lvl_periph_q <= (lvl_periph_q & ~lvl_periph_clr) | lvl_periph_set;
    end
  end

  // --- Instance 2: 16-vector mixed sticky (0..11) + level (12..15), PULSE_NEW (MSI)
  logic [11:0] msi_hw_sticky    = 12'h000;
  logic [3:0]  msi_periph_set   = 4'h0;
  logic [3:0]  msi_periph_clr   = 4'h0;
  logic [3:0]  msi_periph_q     = 4'h0;
  logic [15:0] msi_hw_set;
  logic        msi_tb_w1c_en    = 1'b0;
  logic [15:0] msi_tb_w1c_data  = 16'h0000;
  logic        msi_isr_w1c_en   = 1'b0;
  logic [15:0] msi_isr_w1c_data = 16'h0000;
  logic        msi_sw_w1c_en;
  logic [15:0] msi_sw_w1c_data;
  logic        msi_sw_w1s_en    = 1'b0;
  logic [15:0] msi_sw_w1s_data  = 16'h0000;
  logic        msi_mask_wr_en   = 1'b0;
  logic [15:0] msi_mask_wr_data = 16'h0000;
  logic [15:0] msi_irq_mask;
  logic [15:0] msi_status;
  logic [15:0] msi_pending;
  logic        msi_irq_out;
  logic        msi_cpu_pend_q   = 1'b0;
  logic        msi_cpu_ack      = 1'b0;
  bit          msi_isr_en       = 1'b0;

  assign msi_hw_set      = {msi_periph_q, msi_hw_sticky};
  assign msi_sw_w1c_en   = msi_isr_en ? msi_isr_w1c_en   : msi_tb_w1c_en;
  assign msi_sw_w1c_data = msi_isr_en ? msi_isr_w1c_data : msi_tb_w1c_data;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      msi_periph_q   <= 4'h0;
      msi_cpu_pend_q <= 1'b0;
    end else begin
      msi_periph_q <= (msi_periph_q & ~msi_periph_clr) | msi_periph_set;
      if (msi_irq_out) begin
        msi_cpu_pend_q <= 1'b1;
      end else if (msi_cpu_ack) begin
        msi_cpu_pend_q <= 1'b0;
      end
    end
  end

  // --- Instance 3: Buggy RTL with classic W1C race bug ((sticky | set) & ~w1c)
  logic [15:0] bug_hw_set       = 16'h0000;
  logic        bug_sw_w1c_en    = 1'b0;
  logic [15:0] bug_sw_w1c_data  = 16'h0000;
  logic        bug_sw_w1s_en    = 1'b0;
  logic [15:0] bug_sw_w1s_data  = 16'h0000;
  logic        bug_mask_wr_en   = 1'b0;
  logic [15:0] bug_mask_wr_data = 16'h0000;
  logic [15:0] bug_irq_mask;
  logic [15:0] bug_status;
  logic [15:0] bug_pending;
  logic        bug_irq_out;

  // --- Instance 4: Fault-injection wrapper for isolated mismatch/timeout/X tests
  logic [15:0] flt_hw_set       = 16'h0000;
  logic        flt_sw_w1c_en    = 1'b0;
  logic [15:0] flt_sw_w1c_data  = 16'h0000;
  logic        flt_sw_w1s_en    = 1'b0;
  logic [15:0] flt_sw_w1s_data  = 16'h0000;
  logic        flt_mask_wr_en   = 1'b0;
  logic [15:0] flt_mask_wr_data = 16'h0000;
  logic [15:0] flt_irq_mask;
  logic [15:0] flt_raw_status;
  logic [15:0] flt_raw_pending;
  logic        flt_raw_irq_out;
  logic [15:0] flt_status_xor   = 16'h0000;
  logic [15:0] flt_pending_xor  = 16'h0000;
  logic        flt_irq_out_xor  = 1'b0;

  always #5ns clk = ~clk;

  rtl_irq_ctrl #(
    .N              (N_VEC),
    .LEVEL_VEC_MASK (16'hF000),
    .OUT_MODE       (32'd0),
    .BUG_W1C_RACE   (1'b0)
  ) u_dut_lvl (
    .clk             (clk),
    .rst_n           (rst_n),
    .hw_set          (lvl_hw_set),
    .sw_w1c_en       (lvl_sw_w1c_en),
    .sw_w1c_data     (lvl_sw_w1c_data),
    .sw_w1s_en       (lvl_sw_w1s_en),
    .sw_w1s_data     (lvl_sw_w1s_data),
    .sw_mask_wr_en   (lvl_mask_wr_en),
    .sw_mask_wr_data (lvl_mask_wr_data),
    .irq_mask        (lvl_irq_mask),
    .status          (lvl_status),
    .pending         (lvl_pending),
    .irq_out         (lvl_irq_out)
  );

  rtl_irq_ctrl #(
    .N              (N_VEC),
    .LEVEL_VEC_MASK (16'hF000),
    .OUT_MODE       (32'd2),
    .BUG_W1C_RACE   (1'b0)
  ) u_dut_msi (
    .clk             (clk),
    .rst_n           (rst_n),
    .hw_set          (msi_hw_set),
    .sw_w1c_en       (msi_sw_w1c_en),
    .sw_w1c_data     (msi_sw_w1c_data),
    .sw_w1s_en       (msi_sw_w1s_en),
    .sw_w1s_data     (msi_sw_w1s_data),
    .sw_mask_wr_en   (msi_mask_wr_en),
    .sw_mask_wr_data (msi_mask_wr_data),
    .irq_mask        (msi_irq_mask),
    .status          (msi_status),
    .pending         (msi_pending),
    .irq_out         (msi_irq_out)
  );

  rtl_irq_ctrl #(
    .N              (N_VEC),
    .LEVEL_VEC_MASK (16'hF000),
    .OUT_MODE       (32'd0),
    .BUG_W1C_RACE   (1'b1)
  ) u_dut_race_bug (
    .clk             (clk),
    .rst_n           (race_bug_rst_n),
    .hw_set          (bug_hw_set),
    .sw_w1c_en       (bug_sw_w1c_en),
    .sw_w1c_data     (bug_sw_w1c_data),
    .sw_w1s_en       (bug_sw_w1s_en),
    .sw_w1s_data     (bug_sw_w1s_data),
    .sw_mask_wr_en   (bug_mask_wr_en),
    .sw_mask_wr_data (bug_mask_wr_data),
    .irq_mask        (bug_irq_mask),
    .status          (bug_status),
    .pending         (bug_pending),
    .irq_out         (bug_irq_out)
  );

  rtl_irq_ctrl #(
    .N              (N_VEC),
    .LEVEL_VEC_MASK (16'hF000),
    .OUT_MODE       (32'd1),
    .BUG_W1C_RACE   (1'b0)
  ) u_dut_flt (
    .clk             (clk),
    .rst_n           (flt_rst_n),
    .hw_set          (flt_hw_set),
    .sw_w1c_en       (flt_sw_w1c_en),
    .sw_w1c_data     (flt_sw_w1c_data),
    .sw_w1s_en       (flt_sw_w1s_en),
    .sw_w1s_data     (flt_sw_w1s_data),
    .sw_mask_wr_en   (flt_mask_wr_en),
    .sw_mask_wr_data (flt_mask_wr_data),
    .irq_mask        (flt_irq_mask),
    .status          (flt_raw_status),
    .pending         (flt_raw_pending),
    .irq_out         (flt_raw_irq_out)
  );

  std_irq_if #(.N(N_VEC)) u_lvl_if (.clk(clk), .rst_n(rst_n));
  std_irq_if #(.N(N_VEC)) u_msi_if (.clk(clk), .rst_n(rst_n));
  std_irq_if #(.N(N_VEC)) u_bug_if (.clk(clk), .rst_n(race_bug_rst_n));
  std_irq_if #(.N(N_VEC)) u_flt_if (.clk(clk), .rst_n(flt_rst_n));

  assign u_lvl_if.hw_set      = lvl_hw_set;
  assign u_lvl_if.sw_w1c_en   = lvl_sw_w1c_en;
  assign u_lvl_if.sw_w1c_data = lvl_sw_w1c_data;
  assign u_lvl_if.sw_w1s_en   = lvl_sw_w1s_en;
  assign u_lvl_if.sw_w1s_data = lvl_sw_w1s_data;
  assign u_lvl_if.irq_mask    = lvl_irq_mask;
  assign u_lvl_if.status      = lvl_status;
  assign u_lvl_if.pending     = lvl_pending;
  assign u_lvl_if.irq_out     = lvl_irq_out;

  assign u_msi_if.hw_set      = msi_hw_set;
  assign u_msi_if.sw_w1c_en   = msi_sw_w1c_en;
  assign u_msi_if.sw_w1c_data = msi_sw_w1c_data;
  assign u_msi_if.sw_w1s_en   = msi_sw_w1s_en;
  assign u_msi_if.sw_w1s_data = msi_sw_w1s_data;
  assign u_msi_if.irq_mask    = msi_irq_mask;
  assign u_msi_if.status      = msi_status;
  assign u_msi_if.pending     = msi_pending;
  assign u_msi_if.irq_out     = msi_irq_out;

  assign u_bug_if.hw_set      = bug_hw_set;
  assign u_bug_if.sw_w1c_en   = bug_sw_w1c_en;
  assign u_bug_if.sw_w1c_data = bug_sw_w1c_data;
  assign u_bug_if.sw_w1s_en   = bug_sw_w1s_en;
  assign u_bug_if.sw_w1s_data = bug_sw_w1s_data;
  assign u_bug_if.irq_mask    = bug_irq_mask;
  assign u_bug_if.status      = bug_status;
  assign u_bug_if.pending     = bug_pending;
  assign u_bug_if.irq_out     = bug_irq_out;

  assign u_flt_if.hw_set      = flt_hw_set;
  assign u_flt_if.sw_w1c_en   = flt_sw_w1c_en;
  assign u_flt_if.sw_w1c_data = flt_sw_w1c_data;
  assign u_flt_if.sw_w1s_en   = flt_sw_w1s_en;
  assign u_flt_if.sw_w1s_data = flt_sw_w1s_data;
  assign u_flt_if.irq_mask    = flt_irq_mask;
  assign u_flt_if.status      = flt_raw_status  ^ flt_status_xor;
  assign u_flt_if.pending     = flt_raw_pending ^ flt_pending_xor;
  assign u_flt_if.irq_out     = flt_raw_irq_out ^ flt_irq_out_xor;

  // Concurrent ISR responder for combinational-level interrupt controller
  initial begin
    forever begin
      @(posedge clk);
      if (!rst_n || !lvl_isr_en) begin
        lvl_isr_w1c_en   <= 1'b0;
        lvl_isr_w1c_data <= 16'h0000;
        lvl_periph_clr   <= 4'h0;
      end else if (lvl_irq_out === 1'b1) begin
        int unsigned lat;
        logic [15:0] snap_pend;
        lat = $urandom_range(1, 4);
        repeat (lat) @(posedge clk);
        if (rst_n && lvl_isr_en) begin
          snap_pend = lvl_pending;
          lvl_periph_clr   <= snap_pend[15:12];
          lvl_isr_w1c_en   <= ((snap_pend & 16'h0FFF) != 16'h0000);
          lvl_isr_w1c_data <= snap_pend & 16'h0FFF;
          @(posedge clk);
          lvl_periph_clr   <= 4'h0;
          lvl_isr_w1c_en   <= 1'b0;
          lvl_isr_w1c_data <= 16'h0000;
          @(posedge clk);
        end
      end else begin
        lvl_isr_w1c_en   <= 1'b0;
        lvl_isr_w1c_data <= 16'h0000;
        lvl_periph_clr   <= 4'h0;
      end
    end
  end

  // Concurrent ISR responder for MSI pulse interrupt controller
  initial begin
    forever begin
      @(posedge clk);
      if (!rst_n || !msi_isr_en) begin
        msi_isr_w1c_en   <= 1'b0;
        msi_isr_w1c_data <= 16'h0000;
        msi_periph_clr   <= 4'h0;
        msi_cpu_ack      <= 1'b0;
      end else if (msi_cpu_pend_q || (msi_pending != 16'h0000)) begin
        int unsigned lat;
        logic [15:0] snap_pend;
        lat = $urandom_range(1, 3);
        repeat (lat) @(posedge clk);
        if (rst_n && msi_isr_en) begin
          snap_pend = msi_pending;
          msi_cpu_ack      <= 1'b1;
          msi_periph_clr   <= snap_pend[15:12];
          msi_isr_w1c_en   <= ((snap_pend & 16'h0FFF) != 16'h0000);
          msi_isr_w1c_data <= snap_pend & 16'h0FFF;
          @(posedge clk);
          msi_cpu_ack      <= 1'b0;
          msi_periph_clr   <= 4'h0;
          msi_isr_w1c_en   <= 1'b0;
          msi_isr_w1c_data <= 16'h0000;
          @(posedge clk);
        end
      end else begin
        msi_isr_w1c_en   <= 1'b0;
        msi_isr_w1c_data <= 16'h0000;
        msi_periph_clr   <= 4'h0;
        msi_cpu_ack      <= 1'b0;
      end
    end
  end

  //----------------------------------------------------------------------------
  // Class: irq_err_catcher
  //
  // std_irq unit testbench reference class `irq_err_catcher`.
  //----------------------------------------------------------------------------
  class irq_err_catcher extends uvm_report_catcher;
    `uvm_object_utils(irq_err_catcher)

    bit    arm        = 1'b0;
    string expect_id  = "";
    int    caught_cnt = 0;

    // Function: new
    //
    // Constructs `irq_err_catcher`.
    function new(string name = "irq_err_catcher");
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
  endclass : irq_err_catcher

  //----------------------------------------------------------------------------
  // Class: irq_item_sub
  //
  // std_irq unit testbench reference class `irq_item_sub`.
  //----------------------------------------------------------------------------
  class irq_item_sub extends uvm_subscriber #(std_irq_item #(N_VEC));
    `uvm_component_utils(irq_item_sub)

    std_irq_item #(N_VEC) items[$];
    int unsigned          assert_cnt = 32'd0;
    int unsigned          clear_cnt  = 32'd0;
    int unsigned          race_cnt   = 32'd0;

    // Function: new
    //
    // Constructs `irq_item_sub`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: write
    //
    // Executes `write`.
    virtual function void write(std_irq_item #(N_VEC) t);
      std_irq_item #(N_VEC) cloned;
      cloned = std_irq_item#(N_VEC)::type_id::create("cloned");
      cloned.do_copy(t);
      items.push_back(cloned);
      case (cloned.kind)
        STD_IRQ_EV_ASSERT: assert_cnt++;
        STD_IRQ_EV_CLEAR:  clear_cnt++;
        STD_IRQ_EV_RACE:   race_cnt++;
        default: begin end
      endcase
    endfunction : write
  endclass : irq_item_sub

  //----------------------------------------------------------------------------
  // Class: std_irq_test
  //
  // std_irq unit testbench reference class `std_irq_test`.
  //----------------------------------------------------------------------------
  class std_irq_test extends uvm_test;
    `uvm_component_utils(std_irq_test)

    std_irq_monitor #(N_VEC) lvl_mon;
    std_irq_monitor #(N_VEC) msi_mon;
    std_irq_monitor #(N_VEC) bug_mon;
    std_irq_monitor #(N_VEC) flt_mon;
    std_irq_ref #(N_VEC)     msi_ref;
    irq_item_sub             lvl_sub;
    irq_err_catcher          catcher;

    // Function: new
    //
    // Constructs `std_irq_test`.
    function new(string name = "std_irq_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction : new

    // Function: check_cond
    //
    // Executes `check_cond`.
    function void check_cond(bit cond, string msg);
      if (!cond) begin
        `uvm_fatal("STD_IRQ_TEST", msg)
      end
    endfunction : check_cond

    // Function: cfg_mixed_modes
    //
    // Executes `cfg_mixed_modes`.
    function void cfg_mixed_modes(std_irq_ref #(N_VEC) r);
      r.set_all_src_modes(STD_IRQ_STICKY_W1C);
      for (int unsigned i = 32'd12; i < N_VEC; i++) begin
        r.set_src_mode(i, STD_IRQ_LEVEL_RAW);
      end
      r.set_race_prio(STD_IRQ_HW_SET_WINS);
      r.set_mask_active_high(1'b1);
    endfunction : cfg_mixed_modes

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);

      lvl_mon = std_irq_monitor#(N_VEC)::type_id::create("lvl_mon", this);
      msi_mon = std_irq_monitor#(N_VEC)::type_id::create("msi_mon", this);
      bug_mon = std_irq_monitor#(N_VEC)::type_id::create("bug_mon", this);
      flt_mon = std_irq_monitor#(N_VEC)::type_id::create("flt_mon", this);
      lvl_sub = irq_item_sub::type_id::create("lvl_sub", this);

      // lvl_mon uses its internal std_irq_ref #(16)
      lvl_mon.set_vif(u_lvl_if);
      lvl_mon.set_max_service_cycles(32'd32);
      cfg_mixed_modes(lvl_mon.get_ref_model());
      lvl_mon.get_ref_model().set_out_mode(STD_IRQ_OUT_LEVEL_COMB);

      // msi_mon uses an attached std_irq_ref #(16) in STD_IRQ_OUT_PULSE_NEW mode
      msi_ref = std_irq_ref#(N_VEC)::type_id::create("msi_ref");
      cfg_mixed_modes(msi_ref);
      msi_ref.set_out_mode(STD_IRQ_OUT_PULSE_NEW);
      msi_mon.set_vif(u_msi_if);
      msi_mon.set_ref_model(msi_ref);
      msi_mon.set_max_service_cycles(32'd32);

      // bug_mon monitors the RTL with classic W1C race bug (disabled until negative phase)
      bug_mon.set_vif(u_bug_if);
      cfg_mixed_modes(bug_mon.get_ref_model());
      bug_mon.get_ref_model().set_out_mode(STD_IRQ_OUT_LEVEL_COMB);
      bug_mon.set_enabled(1'b0);

      // flt_mon monitors registered-level OUT_MODE=1 DUT + fault-injection muxes
      flt_mon.set_vif(u_flt_if);
      cfg_mixed_modes(flt_mon.get_ref_model());
      flt_mon.get_ref_model().set_out_mode(STD_IRQ_OUT_LEVEL_REG);
      flt_mon.set_enabled(1'b0);

      catcher = irq_err_catcher::type_id::create("catcher");
      uvm_report_cb::add(null, catcher);
    endfunction : build_phase

    // Function: connect_phase
    //
    // UVM `connect_phase` hook.
    virtual function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      lvl_mon.ap.connect(lvl_sub.analysis_export);
    endfunction : connect_phase

    // Task: write_lvl_mask
    //
    // Executes `write_lvl_mask`.
    task write_lvl_mask(logic [15:0] mask_v);
      lvl_mask_wr_en   <= 1'b1;
      lvl_mask_wr_data <= mask_v;
      @(posedge clk);
      lvl_mask_wr_en   <= 1'b0;
      lvl_mask_wr_data <= 16'h0000;
      @(posedge clk);
    endtask : write_lvl_mask

    // Task: verify_sticky_level_w1s_mask_and_isr
    //
    // Executes `verify_sticky_level_w1s_mask_and_isr`.
    task verify_sticky_level_w1s_mask_and_isr();
      lvl_isr_en = 1'b1;
      msi_isr_en = 1'b1;

      // Randomized mixed sticky (0..11), peripheral level (12..15), and SW W1S traffic
      for (int iter = 0; iter < 24; iter++) begin
        logic [11:0] r_sticky;
        logic [3:0]  r_lvl;
        logic [11:0] r_w1s;
        bit          do_w1s;
        r_sticky = 12'($urandom_range(1, 16'h0FFF));
        r_lvl    = (iter % 3 == 0) ? 4'($urandom_range(1, 4'hF)) : 4'h0;
        do_w1s   = (iter % 4 == 1);
        r_w1s    = do_w1s ? 12'($urandom_range(1, 16'h0FFF)) : 12'h000;

        lvl_hw_sticky   <= r_sticky;
        lvl_periph_set  <= r_lvl;
        lvl_sw_w1s_en   <= do_w1s;
        lvl_sw_w1s_data <= {4'h0, r_w1s};

        msi_hw_sticky   <= r_sticky;
        msi_periph_set  <= r_lvl;
        msi_sw_w1s_en   <= do_w1s;
        msi_sw_w1s_data <= {4'h0, r_w1s};
        @(posedge clk);

        lvl_hw_sticky   <= 12'h000;
        lvl_periph_set  <= 4'h0;
        lvl_sw_w1s_en   <= 1'b0;
        lvl_sw_w1s_data <= 16'h0000;

        msi_hw_sticky   <= 12'h000;
        msi_periph_set  <= 4'h0;
        msi_sw_w1s_en   <= 1'b0;
        msi_sw_w1s_data <= 16'h0000;

        repeat ($urandom_range(3, 6)) @(posedge clk);
      end

      // Wait for ISRs to drain all active vectors
      repeat (16) @(posedge clk);
      check_cond(lvl_status == 16'h0000 && lvl_pending == 16'h0000,
                 "All sticky and level vectors on u_dut_lvl must drain to 0");
      check_cond(msi_status == 16'h0000 && msi_pending == 16'h0000,
                 "All sticky and level vectors on u_dut_msi must drain to 0");

      // Dynamic mask test: mask bits 0..3, trigger them via W1S + HW, confirm pending==0
      write_lvl_mask(16'h000F);
      lvl_hw_sticky   <= 12'h003;
      lvl_sw_w1s_en   <= 1'b1;
      lvl_sw_w1s_data <= 16'h000C;
      @(posedge clk);
      lvl_hw_sticky   <= 12'h000;
      lvl_sw_w1s_en   <= 1'b0;
      lvl_sw_w1s_data <= 16'h0000;
      repeat (3) @(posedge clk);
      check_cond((lvl_status & 16'h000F) == 16'h000F,
                 "Masked sticky bits 0..3 must still latch in status");
      check_cond((lvl_pending & 16'h000F) == 16'h0000,
                 "Masked sticky bits 0..3 must not assert in pending");

      // Unmask bits 0..3 and let ISR responder service and clear them
      write_lvl_mask(16'h0000);
      repeat (12) @(posedge clk);
      check_cond(lvl_status == 16'h0000 && lvl_pending == 16'h0000,
                 "Unmasked sticky bits 0..3 must be serviced by ISR");
      check_cond(lvl_mon.get_error_count() == 32'd0,
                 "lvl_mon must record 0 errors across mixed ISR + mask traffic");
      check_cond(msi_mon.get_error_count() == 32'd0,
                 "msi_mon must record 0 errors across MSI pulse traffic");
    endtask : verify_sticky_level_w1s_mask_and_isr

    // Task: verify_same_cycle_w1c_races
    //
    // Executes `verify_same_cycle_w1c_races`.
    task verify_same_cycle_w1c_races();
      std_irq_item #(N_VEC) cmp_item;

      // Pause auto-ISR to orchestrate deterministic + burst simultaneous hw_set + sw_w1c
      lvl_isr_en = 1'b0;
      msi_isr_en = 1'b0;
      repeat (2) @(posedge clk);

      // Prime all 12 sticky vectors high first
      lvl_hw_sticky <= 12'hFFF;
      msi_hw_sticky <= 12'hFFF;
      @(posedge clk);
      lvl_hw_sticky <= 12'h000;
      msi_hw_sticky <= 12'h000;
      @(posedge clk);
      check_cond((lvl_status & 16'h0FFF) == 16'h0FFF,
                 "All 12 sticky vectors must be primed to 1 before race burst");

      // Drive 8 consecutive clock edges of simultaneous hw_set + sw_w1c collisions!
      for (int b = 0; b < 8; b++) begin
        logic [11:0] race_mask;
        race_mask = (b == 0) ? 12'hFFF : 12'($urandom_range(1, 16'h0FFF));
        lvl_hw_sticky   <= race_mask;
        lvl_tb_w1c_en   <= 1'b1;
        lvl_tb_w1c_data <= {4'h0, race_mask};

        msi_hw_sticky   <= race_mask;
        msi_tb_w1c_en   <= 1'b1;
        msi_tb_w1c_data <= {4'h0, race_mask};
        @(posedge clk);
      end

      lvl_hw_sticky   <= 12'h000;
      lvl_tb_w1c_en   <= 1'b0;
      lvl_tb_w1c_data <= 16'h0000;
      msi_hw_sticky   <= 12'h000;
      msi_tb_w1c_en   <= 1'b0;
      msi_tb_w1c_data <= 16'h0000;
      @(posedge clk);
      @(posedge clk);

      // Because HW_SET_WINS on every race edge, all 12 sticky vectors MUST remain 1!
      check_cond((lvl_status & 16'h0FFF) == 16'h0FFF,
                 "Zero interrupts may be lost across simultaneous hw_set + sw_w1c burst (lvl)");
      check_cond((msi_status & 16'h0FFF) == 16'h0FFF,
                 "Zero interrupts may be lost across simultaneous hw_set + sw_w1c burst (msi)");
      check_cond(lvl_mon.get_total_races() >= 64'd12,
                 "lvl_mon must record same_cycle_races >= 12");
      check_cond(msi_mon.get_total_races() >= 64'd12,
                 "msi_mon must record same_cycle_races >= 12");
      for (int unsigned i = 32'd0; i < 32'd12; i++) begin
        std_irq_vec_stat_t st;
        st = lvl_mon.get_vec_stat(i);
        check_cond(st.same_cycle_races > 64'd0,
                   $sformatf("Sticky vector %0d must record same_cycle_races > 0", i));
      end

      // Re-enable ISR responders to service all 12 preserved interrupts
      lvl_isr_en = 1'b1;
      msi_isr_en = 1'b1;
      repeat (16) @(posedge clk);
      check_cond(lvl_status == 16'h0000 && msi_status == 16'h0000,
                 "All preserved race interrupts must drain cleanly once ISR resumes");
      check_cond(lvl_mon.get_error_count() == 32'd0 && msi_mon.get_error_count() == 32'd0,
                 "Zero protocol errors during same-cycle W1C race bursts");

      // Verify subscriber items and std_irq_item methods
      check_cond(lvl_sub.assert_cnt > 32'd0 &&
                 lvl_sub.clear_cnt  > 32'd0 &&
                 lvl_sub.race_cnt   > 32'd0,
                 "Subscriber must receive ASSERT, CLEAR, and RACE items");
      cmp_item = std_irq_item#(N_VEC)::type_id::create("cmp_item");
      cmp_item.do_copy(lvl_sub.items[0]);
      check_cond(cmp_item.compare(lvl_sub.items[0]),
                 "std_irq_item do_copy and do_compare must match");
      check_cond(cmp_item.convert2string() != "",
                 "std_irq_item convert2string must return non-empty text");

      // Warm reset episode verification
      lvl_isr_en = 1'b0;
      msi_isr_en = 1'b0;
      rst_n <= 1'b0;
      repeat (2) @(posedge clk);
      rst_n <= 1'b1;
      @(posedge clk);
      check_cond(lvl_mon.get_reset_count() == 32'd2,
                 "Warm mid-test reset must increment lvl_mon reset_count to 2");
    endtask : verify_same_cycle_w1c_races

    // Task: verify_negative_fault_injections
    //
    // Executes `verify_negative_fault_injections`.
    task verify_negative_fault_injections();
      // -----------------------------------------------------------------------
      // 1) Classic RTL W1C race bug -> STD_IRQ_RACE_LOST
      // -----------------------------------------------------------------------
      race_bug_rst_n <= 1'b0;
      bug_mon.set_enabled(1'b1);
      repeat (2) @(posedge clk);
      race_bug_rst_n <= 1'b1;
      @(posedge clk);

      // Mask bit 0 so pending/irq_out stay 0 and isolate status check cleanly
      bug_mask_wr_en   <= 1'b1;
      bug_mask_wr_data <= 16'h0001;
      @(posedge clk);
      bug_mask_wr_en   <= 1'b0;
      bug_mask_wr_data <= 16'h0000;
      @(posedge clk);

      // Latch bit 0 first
      bug_hw_set <= 16'h0001;
      @(posedge clk);
      bug_hw_set <= 16'h0000;
      @(posedge clk);

      // Drive simultaneous hw_set[0] + sw_w1c[0] on buggy RTL ((status|set)&~w1c)
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_IRQ_RACE_LOST";
      catcher.caught_cnt = 0;
      bug_hw_set      <= 16'h0001;
      bug_sw_w1c_en   <= 1'b1;
      bug_sw_w1c_data <= 16'h0001;
      @(posedge clk);
      bug_hw_set      <= 16'h0000;
      bug_sw_w1c_en   <= 1'b0;
      bug_sw_w1c_data <= 16'h0000;
      @(posedge clk); // Cycle t+1: buggy status[0]==0 vs exp_status[0]==1!
      @(negedge clk); // Ensure bug_mon samples cycle t+1 before disabling (IEEE 1800 §4.7)
      bug_mon.set_enabled(1'b0);
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "Classic RTL W1C race bug must trigger exactly 1 STD_IRQ_RACE_LOST");
      catcher.arm = 1'b0;

      // Bring up flt_mon on registered-level DUT for remaining 5 fault injections
      flt_rst_n <= 1'b0;
      flt_mon.set_enabled(1'b1);
      repeat (2) @(posedge clk);
      flt_rst_n <= 1'b1;
      @(posedge clk);

      // -----------------------------------------------------------------------
      // 2) STD_IRQ_STATUS_MISMATCH (corrupt status without a W1C race)
      // -----------------------------------------------------------------------
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_IRQ_STATUS_MISMATCH";
      catcher.caught_cnt = 0;
      flt_status_xor <= 16'h0004;
      @(posedge clk);
      flt_status_xor <= 16'h0000;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "Corrupted status must trigger exactly 1 STD_IRQ_STATUS_MISMATCH");
      catcher.arm = 1'b0;

      // -----------------------------------------------------------------------
      // 3) STD_IRQ_PENDING_MISMATCH (mask bug corrupting pending only)
      // -----------------------------------------------------------------------
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_IRQ_PENDING_MISMATCH";
      catcher.caught_cnt = 0;
      flt_pending_xor <= 16'h0008;
      @(posedge clk);
      flt_pending_xor <= 16'h0000;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "Mask bug on pending must trigger exactly 1 STD_IRQ_PENDING_MISMATCH");
      catcher.arm = 1'b0;

      // -----------------------------------------------------------------------
      // 4) STD_IRQ_OUT_MISMATCH (aggregation / pulse output bug)
      // -----------------------------------------------------------------------
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_IRQ_OUT_MISMATCH";
      catcher.caught_cnt = 0;
      flt_irq_out_xor <= 1'b1;
      @(posedge clk);
      flt_irq_out_xor <= 1'b0;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "Corrupted irq_out must trigger exactly 1 STD_IRQ_OUT_MISMATCH");
      catcher.arm = 1'b0;

      // -----------------------------------------------------------------------
      // 5) STD_IRQ_SERVICE_TIMEOUT (stalled ISR exceeding max_service_cycles)
      // -----------------------------------------------------------------------
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_IRQ_SERVICE_TIMEOUT";
      catcher.caught_cnt = 0;
      flt_mon.set_max_service_cycles(32'd4);
      flt_hw_set <= 16'h0002;
      @(posedge clk);
      flt_hw_set <= 16'h0000;
      repeat (6) @(posedge clk);
      flt_sw_w1c_en   <= 1'b1;
      flt_sw_w1c_data <= 16'h0002;
      @(posedge clk);
      flt_sw_w1c_en   <= 1'b0;
      flt_sw_w1c_data <= 16'h0000;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "Stalled ISR (>4 cycles) must trigger exactly 1 STD_IRQ_SERVICE_TIMEOUT");
      catcher.arm = 1'b0;
      flt_mon.set_max_service_cycles(32'd0);

      // -----------------------------------------------------------------------
      // 6) STD_IRQ_CTRL_X (unknown control/status signal detection)
      // -----------------------------------------------------------------------
      catcher.arm        = 1'b1;
      catcher.expect_id  = "STD_IRQ_CTRL_X";
      catcher.caught_cnt = 0;
      flt_mon.set_x_inject(1'b1);
      @(posedge clk);
      flt_mon.set_x_inject(1'b0);
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 "Unknown injection must trigger exactly 1 STD_IRQ_CTRL_X");
      catcher.arm = 1'b0;
      flt_mon.set_enabled(1'b0);
    endtask : verify_negative_fault_injections

    // Task: run_phase
    //
    // UVM `run_phase` hook.
    virtual task run_phase(uvm_phase phase);
      phase.raise_objection(this, "std_irq verification");
      rst_n          <= 1'b0;
      race_bug_rst_n <= 1'b0;
      flt_rst_n      <= 1'b0;
      repeat (3) @(posedge clk);
      rst_n <= 1'b1;
      @(posedge clk);

      verify_sticky_level_w1s_mask_and_isr();
      verify_same_cycle_w1c_races();
      verify_negative_fault_injections();

      phase.drop_objection(this, "std_irq verification complete");
    endtask : run_phase

    // Function: final_phase
    //
    // UVM `final_phase` hook.
    virtual function void final_phase(uvm_phase phase);
      uvm_report_server srv = uvm_report_server::get_server();
      super.final_phase(phase);
      if ((srv.get_severity_count(UVM_ERROR) == 0) &&
          (srv.get_severity_count(UVM_FATAL) == 0)) begin
        `uvm_info("STD_IRQ_TEST", "UVM TEST PASSED", UVM_NONE)
      end else begin
        `uvm_fatal("STD_IRQ_TEST", "UVM TEST FAILED")
      end
    endfunction : final_phase
  endclass : std_irq_test

  initial begin
    run_test();
  end
endmodule : tb_top
