//------------------------------------------------------------------------------
// File: test_std_ecc.sv
// Description: Verilator + UVM 2020.3.1 verification suite for std_ecc_pkg and
//              std_ecc_if across (64,8) RTL SECDED encoder/pipelined decoder,
//              exhaustive 72 single-bit and 2,556 double-bit errors, multi-width
//              SECDED codecs, canonical CRC digests, PPM injection, and fault
//              catching.
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//----------------------------------------------------------------------------
// Module: rtl_secded_enc_64_8
//
// std_ecc unit testbench module `rtl_secded_enc_64_8`.
//----------------------------------------------------------------------------
module rtl_secded_enc_64_8 (
  input  logic [63:0] data_i,
  output logic [7:0]  ecc_o
);
  timeunit 1ns;
  timeprecision 1ps;

  logic [6:0] ham_comb;

  always_comb begin
    int unsigned d_idx;
    ham_comb = 7'd0;
    d_idx    = 32'd0;
    for (int unsigned pos = 32'd1; pos <= 32'd71; pos++) begin
      if ((pos & (pos - 32'd1)) != 32'd0) begin
        for (int unsigned p = 32'd0; p < 32'd7; p++) begin
          if (((pos >> p) & 32'd1) != 32'd0) begin
            ham_comb[p] = ham_comb[p] ^ data_i[d_idx];
          end
        end
        d_idx++;
      end
    end
    ecc_o = {(^data_i) ^ (^ham_comb), ham_comb};
  end
endmodule : rtl_secded_enc_64_8

//----------------------------------------------------------------------------
// Module: rtl_secded_dec_64_8
//
// std_ecc unit testbench module `rtl_secded_dec_64_8`.
//----------------------------------------------------------------------------
module rtl_secded_dec_64_8 (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        valid_i,
  input  logic [63:0] raw_data_i,
  input  logic [7:0]  raw_ecc_i,
  output logic [63:0] corr_data_o,
  output logic [7:0]  syndrome_o,
  output logic        ce_flag_o,
  output logic        ue_flag_o
);
  timeunit 1ns;
  timeprecision 1ps;

  logic [7:0]  reenc_ecc;
  logic [6:0]  ham_syn_c;
  logic        ov_par_c;
  logic [7:0]  syndrome_c;
  logic [63:0] corr_data_c;
  logic        ce_c;
  logic        ue_c;

  rtl_secded_enc_64_8 u_reenc (
    .data_i (raw_data_i),
    .ecc_o  (reenc_ecc)
  );

  always_comb begin
    int unsigned d_idx;
    ham_syn_c   = raw_ecc_i[6:0] ^ reenc_ecc[6:0];
    ov_par_c    = (^raw_data_i) ^ (^raw_ecc_i);
    syndrome_c  = {ov_par_c, ham_syn_c};
    corr_data_c = raw_data_i;
    ce_c        = 1'b0;
    ue_c        = 1'b0;

    if ((ham_syn_c == 7'd0) && (ov_par_c == 1'b0)) begin
      ce_c = 1'b0;
      ue_c = 1'b0;
    end else if ((ham_syn_c == 7'd0) && (ov_par_c == 1'b1)) begin
      ce_c = 1'b1;
      ue_c = 1'b0;
    end else if ((ov_par_c == 1'b1) && (ham_syn_c <= 7'd71)) begin
      ce_c  = 1'b1;
      ue_c  = 1'b0;
      d_idx = 32'd0;
      for (int unsigned pos = 32'd1; pos <= 32'd71; pos++) begin
        if ((pos & (pos - 32'd1)) != 32'd0) begin
          if (pos == int'(ham_syn_c)) begin
            corr_data_c[d_idx] = ~raw_data_i[d_idx];
          end
          d_idx++;
        end
      end
    end else begin
      ce_c = 1'b0;
      ue_c = 1'b1;
    end
  end

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      corr_data_o <= 64'd0;
      syndrome_o  <= 8'd0;
      ce_flag_o   <= 1'b0;
      ue_flag_o   <= 1'b0;
    end else if (valid_i) begin
      corr_data_o <= corr_data_c;
      syndrome_o  <= syndrome_c;
      ce_flag_o   <= ce_c;
      ue_flag_o   <= ue_c;
    end else begin
      ce_flag_o   <= 1'b0;
      ue_flag_o   <= 1'b0;
    end
  end
endmodule : rtl_secded_dec_64_8

//----------------------------------------------------------------------------
// Module: tb_top
//
// std_ecc unit testbench module `tb_top`.
//----------------------------------------------------------------------------
module tb_top;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_ecc_pkg::*;

  logic        clk           = 1'b0;
  logic        rst_n         = 1'b0;

  logic [63:0] enc_data_in   = 64'd0;
  logic [7:0]  enc_ecc_out;

  logic        dut_valid     = 1'b0;
  logic [63:0] dut_raw_data  = 64'd0;
  logic [7:0]  dut_raw_ecc   = 8'd0;
  logic [63:0] dut_corr_data;
  logic [7:0]  dut_syndrome;
  logic        dut_ce_flag;
  logic        dut_ue_flag;

  logic        flt_valid     = 1'b0;
  logic [63:0] flt_raw_data  = 64'd0;
  logic [7:0]  flt_raw_ecc   = 8'd0;
  logic [63:0] flt_corr_data = 64'd0;
  logic [7:0]  flt_syndrome  = 8'd0;
  logic        flt_ce_flag   = 1'b0;
  logic        flt_ue_flag   = 1'b0;

  always #5ns clk = ~clk;

  rtl_secded_enc_64_8 u_enc (
    .data_i (enc_data_in),
    .ecc_o  (enc_ecc_out)
  );

  rtl_secded_dec_64_8 u_dec (
    .clk         (clk),
    .rst_n       (rst_n),
    .valid_i     (dut_valid),
    .raw_data_i  (dut_raw_data),
    .raw_ecc_i   (dut_raw_ecc),
    .corr_data_o (dut_corr_data),
    .syndrome_o  (dut_syndrome),
    .ce_flag_o   (dut_ce_flag),
    .ue_flag_o   (dut_ue_flag)
  );

  std_ecc_if #(.DATA_W(32'd64), .ECC_W(32'd8)) u_dut_if (.clk(clk), .rst_n(rst_n));
  std_ecc_if #(.DATA_W(32'd64), .ECC_W(32'd8)) u_flt_if (.clk(clk), .rst_n(rst_n));

  assign u_dut_if.valid     = dut_valid;
  assign u_dut_if.raw_data  = dut_raw_data;
  assign u_dut_if.raw_ecc   = dut_raw_ecc;
  assign u_dut_if.corr_data = dut_corr_data;
  assign u_dut_if.syndrome  = dut_syndrome;
  assign u_dut_if.ce_flag   = dut_ce_flag;
  assign u_dut_if.ue_flag   = dut_ue_flag;

  assign u_flt_if.valid     = flt_valid;
  assign u_flt_if.raw_data  = flt_raw_data;
  assign u_flt_if.raw_ecc   = flt_raw_ecc;
  assign u_flt_if.corr_data = flt_corr_data;
  assign u_flt_if.syndrome  = flt_syndrome;
  assign u_flt_if.ce_flag   = flt_ce_flag;
  assign u_flt_if.ue_flag   = flt_ue_flag;

  //----------------------------------------------------------------------------
  // Class: ecc_err_catcher
  //
  // std_ecc unit testbench reference class `ecc_err_catcher`.
  //----------------------------------------------------------------------------
  class ecc_err_catcher extends uvm_report_catcher;
    `uvm_object_utils(ecc_err_catcher)

    bit    arm        = 1'b0;
    string expect_id  = "";
    int    caught_cnt = 0;

    // Function: new
    //
    // Constructs `ecc_err_catcher`.
    function new(string name = "ecc_err_catcher");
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
  endclass : ecc_err_catcher

  //----------------------------------------------------------------------------
  // Class: ecc_item_sub
  //
  // std_ecc unit testbench reference class `ecc_item_sub`.
  //----------------------------------------------------------------------------
  class ecc_item_sub extends uvm_subscriber #(std_ecc_item #(32'd64, 32'd8));
    `uvm_component_utils(ecc_item_sub)

    std_ecc_item #(32'd64, 32'd8) items[$];

    // Function: new
    //
    // Constructs `ecc_item_sub`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: write
    //
    // Executes `write`.
    virtual function void write(std_ecc_item #(32'd64, 32'd8) t);
      std_ecc_item #(32'd64, 32'd8) cloned;
      cloned = std_ecc_item#(32'd64, 32'd8)::type_id::create("cloned");
      cloned.do_copy(t);
      items.push_back(cloned);
    endfunction : write
  endclass : ecc_item_sub

  //----------------------------------------------------------------------------
  // Class: std_ecc_test
  //
  // std_ecc unit testbench reference class `std_ecc_test`.
  //----------------------------------------------------------------------------
  class std_ecc_test extends uvm_test;
    `uvm_component_utils(std_ecc_test)

    std_ecc_monitor  #(32'd64, 32'd8) dut_mon;
    std_ecc_monitor  #(32'd64, 32'd8) flt_mon;
    std_ecc_injector #(32'd64, 32'd8) inj;
    ecc_item_sub                      dut_sub;
    ecc_err_catcher                   catcher;

    // Function: new
    //
    // Constructs `std_ecc_test`.
    function new(string name = "std_ecc_test", uvm_component parent = null);
      super.new(name, parent);
    endfunction : new

    // Function: check_cond
    //
    // Executes `check_cond`.
    function void check_cond(bit cond, string msg);
      if (!cond) begin
        `uvm_fatal("STD_ECC_TEST", msg)
      end
    endfunction : check_cond

    // Function: build_phase
    //
    // UVM `build_phase` hook.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      dut_mon = std_ecc_monitor#(32'd64, 32'd8)::type_id::create("dut_mon", this);
      flt_mon = std_ecc_monitor#(32'd64, 32'd8)::type_id::create("flt_mon", this);
      inj     = std_ecc_injector#(32'd64, 32'd8)::type_id::create("inj");
      dut_sub = ecc_item_sub::type_id::create("dut_sub", this);

      dut_mon.set_vif(u_dut_if);
      dut_mon.set_decode_latency(32'd1);

      flt_mon.set_vif(u_flt_if);
      flt_mon.set_decode_latency(32'd0);
      flt_mon.set_enabled(1'b0);

      catcher = ecc_err_catcher::type_id::create("catcher");
      uvm_report_cb::add(null, catcher);
    endfunction : build_phase

    // Function: connect_phase
    //
    // UVM `connect_phase` hook.
    virtual function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      dut_mon.ap.connect(dut_sub.analysis_export);
    endfunction : connect_phase

    // Function: verify_crc_and_parity
    //
    // Executes `verify_crc_and_parity`.
    function void verify_crc_and_parity();
      byte unsigned vec[9];
      int unsigned  c8;
      int unsigned  c16;
      int unsigned  c32;
      int unsigned  c32c;
      int unsigned  c16_modbus;

      vec = '{8'h31, 8'h32, 8'h33, 8'h34, 8'h35, 8'h36, 8'h37, 8'h38, 8'h39};
      c8   = std_ecc_crc::calc_crc(STD_CRC8_ATM,    vec);
      c16  = std_ecc_crc::calc_crc(STD_CRC16_CCITT, vec);
      c32  = std_ecc_crc::calc_crc(STD_CRC32_IEEE,  vec);
      c32c = std_ecc_crc::calc_crc(STD_CRC32C,      vec);
      c16_modbus = std_ecc_crc::calc_custom_crc(
        .width    (32'd16),
        .poly     (32'h0000_8005),
        .init_val (32'h0000_FFFF),
        .refin    (1'b1),
        .refout   (1'b1),
        .xorout   (32'h0000_0000),
        .data     (vec)
      );

      check_cond(c8 == 32'h0000_00F4,
                 $sformatf("STD_CRC8_ATM mismatch: got 0x%02h exp 0xF4", c8));
      check_cond(c16 == 32'h0000_29B1,
                 $sformatf("STD_CRC16_CCITT mismatch: got 0x%04h exp 0x29B1", c16));
      check_cond(c32 == 32'hCBF4_3926,
                 $sformatf("STD_CRC32_IEEE mismatch: got 0x%08h exp 0xCBF43926", c32));
      check_cond(c32c == 32'hE306_9283,
                 $sformatf("STD_CRC32C mismatch: got 0x%08h exp 0xE3069283", c32c));
      check_cond(c16_modbus == 32'h0000_4B37,
                 $sformatf("Custom CRC16/MODBUS mismatch: got 0x%04h exp 0x4B37", c16_modbus));

      check_cond(std_ecc_crc::even_parity(64'h0000_0000_0000_0000, 32'd64) == 1'b0,
                 "even_parity(0) must be 0");
      check_cond(std_ecc_crc::odd_parity(64'h0000_0000_0000_0000, 32'd64) == 1'b1,
                 "odd_parity(0) must be 1");
      check_cond(std_ecc_crc::even_parity(64'hFFFF_FFFF_0000_0007, 32'd8) == 1'b1,
                 "even_parity(8'h07, 8) must be 1");
      check_cond(std_ecc_crc::odd_parity(64'hFFFF_FFFF_0000_0007, 32'd8) == 1'b0,
                 "odd_parity(8'h07, 8) must be 0");
    endfunction : verify_crc_and_parity

    // Function: verify_multi_width_secded
    //
    // Executes `verify_multi_width_secded`.
    function void verify_multi_width_secded();
      begin
        logic [7:0]      d8 = 8'hA5;
        logic [4:0]      e5 = std_ecc_secded#(32'd8, 32'd5)::encode(d8);
        logic [7:0]      cd8;
        logic [4:0]      syn5;
        std_ecc_status_e st;
        int              pos;
        check_cond(std_ecc_secded#(32'd8, 32'd5)::is_valid_config(), "(8,5) valid");
        for (int unsigned b = 32'd0; b < 32'd13; b++) begin
          logic [7:0] rd = (b < 32'd8) ? (d8 ^ (8'h01 << b)) : d8;
          logic [4:0] re = (b >= 32'd8) ? (e5 ^ (5'h01 << (b - 32'd8))) : e5;
          std_ecc_secded#(32'd8, 32'd5)::decode(rd, re, cd8, syn5, st, pos);
          check_cond((st == STD_ECC_CE) && (cd8 == d8) && (pos == int'(b)),
                     $sformatf("(8,5) single-bit %0d decode mismatch", b));
        end
      end

      begin
        logic [15:0]     d16 = 16'hBEEF;
        logic [5:0]      e6  = std_ecc_secded#(32'd16, 32'd6)::encode(d16);
        logic [15:0]     cd16;
        logic [5:0]      syn6;
        std_ecc_status_e st;
        int              pos;
        check_cond(std_ecc_secded#(32'd16, 32'd6)::is_valid_config(), "(16,6) valid");
        std_ecc_secded#(32'd16, 32'd6)::decode(d16 ^ 16'h8001, e6, cd16, syn6, st, pos);
        check_cond((st == STD_ECC_UE) && (pos == -1), "(16,6) double-bit must be UE");
      end

      begin
        logic [31:0]     d32 = 32'hDEAD_C0DE;
        logic [6:0]      e7  = std_ecc_secded#(32'd32, 32'd7)::encode(d32);
        logic [31:0]     cd32;
        logic [6:0]      syn7;
        std_ecc_status_e st;
        int              pos;
        check_cond(std_ecc_secded#(32'd32, 32'd7)::is_valid_config(), "(32,7) valid");
        for (int unsigned b = 32'd0; b < 32'd39; b++) begin
          logic [31:0] rd = (b < 32'd32) ? (d32 ^ (32'h1 << b)) : d32;
          logic [6:0]  re = (b >= 32'd32) ? (e7 ^ (7'h01 << (b - 32'd32))) : e7;
          std_ecc_secded#(32'd32, 32'd7)::decode(rd, re, cd32, syn7, st, pos);
          check_cond((st == STD_ECC_CE) && (cd32 == d32) && (pos == int'(b)),
                     $sformatf("(32,7) single-bit %0d decode mismatch", b));
        end
      end

      begin
        logic [127:0]    d128 = 128'h0123_4567_89AB_CDEF_FEDC_BA98_7654_3210;
        logic [8:0]      e9   = std_ecc_secded#(32'd128, 32'd9)::encode(d128);
        logic [127:0]    cd128;
        logic [8:0]      syn9;
        std_ecc_status_e st;
        int              pos;
        check_cond(std_ecc_secded#(32'd128, 32'd9)::is_valid_config(), "(128,9) valid");
        std_ecc_secded#(32'd128, 32'd9)::decode(d128 ^ (128'h1 << 127), e9, cd128, syn9, st, pos);
        check_cond((st == STD_ECC_CE) && (cd128 == d128) && (pos == 127),
                   "(128,9) MSB data CE mismatch");
        std_ecc_secded#(32'd128, 32'd9)::decode(d128, e9 ^ 9'h100, cd128, syn9, st, pos);
        check_cond((st == STD_ECC_CE) && (cd128 == d128) && (pos == 136),
                   "(128,9) overall parity CE mismatch");
      end

      begin
        logic [63:0]     base_d = 64'hA5A5_5A5A_C3C3_3C3C;
        logic [7:0]      base_e = std_ecc_secded#(32'd64, 32'd8)::encode(base_d);
        logic [63:0]     cd;
        logic [7:0]      syn;
        std_ecc_status_e st;
        int              pos;
        int unsigned     pairs_checked = 32'd0;
        for (int unsigned i = 32'd0; i < 32'd72; i++) begin
          for (int unsigned j = i + 32'd1; j < 32'd72; j++) begin
            logic [63:0] rd;
            logic [7:0]  re;
            inj.inject_double_bit(base_d, base_e, i, j, rd, re);
            std_ecc_secded#(32'd64, 32'd8)::decode(rd, re, cd, syn, st, pos);
            check_cond((st == STD_ECC_UE) && (pos == -1),
                       $sformatf("C(72,2) pair (%0d,%0d) must decode as STD_ECC_UE", i, j));
            pairs_checked++;
          end
        end
        check_cond(pairs_checked == 32'd2556, "Must check all 2,556 C(72,2) pairs");
        inj.reset_stats();

        std_ecc_secded#(32'd64, 32'd8)::decode(
          base_d, base_e ^ 8'b0110_0100, cd, syn, st, pos);
        check_cond((st == STD_ECC_UE) && (pos == -1),
                   "Out-of-range 3-bit odd syndrome (100 > 71) must classify as STD_ECC_UE");
      end
    endfunction : verify_multi_width_secded

    // Task: drive_dut_word
    //
    // Executes `drive_dut_word`.
    task drive_dut_word(logic [63:0] raw_d, logic [7:0] raw_e);
      dut_valid    <= 1'b1;
      dut_raw_data <= raw_d;
      dut_raw_ecc  <= raw_e;
      @(posedge clk);
    endtask : drive_dut_word

    // Task: idle_dut
    //
    // Executes `idle_dut`.
    task idle_dut();
      dut_valid    <= 1'b0;
      dut_raw_data <= 64'd0;
      dut_raw_ecc  <= 8'd0;
      @(posedge clk);
      // Settle past the Active/NBA sampling region of the final word before checks (IEEE §4.7).
      @(negedge clk);
    endtask : idle_dut

    // Task: verify_rtl_secded_exhaustively
    //
    // Executes `verify_rtl_secded_exhaustively`.
    task verify_rtl_secded_exhaustively();
      logic [63:0] base_d;
      logic [7:0]  base_e;
      int unsigned dbl_cnt;

      for (int unsigned i = 32'd0; i < 32'd32; i++) begin
        logic [63:0] d;
        logic [7:0]  exp_e;
        d = {32'hCAFE_0000 + i, 32'hDEAD_BEEF ^ (i * 32'h0101_0101)};
        enc_data_in = d;
        #1ps;
        exp_e = std_ecc_secded#(32'd64, 32'd8)::encode(d);
        check_cond(enc_ecc_out === exp_e,
                   $sformatf("RTL encoder mismatch on word %0d", i));
        drive_dut_word(d, enc_ecc_out);
      end
      idle_dut();
      check_cond(dut_mon.get_clean_count() == 64'd32, "Must observe 32 clean RTL beats");

      base_d = 64'hF0E1_D2C3_B4A5_9687;
      base_e = std_ecc_secded#(32'd64, 32'd8)::encode(base_d);
      inj.reset_stats();
      for (int unsigned b = 32'd0; b < 32'd72; b++) begin
        logic [63:0]     rd;
        logic [7:0]      re;
        logic [63:0]     cd;
        logic [7:0]      syn;
        std_ecc_status_e st;
        int              pos;
        inj.inject_single_bit(base_d, base_e, b, rd, re);
        std_ecc_secded#(32'd64, 32'd8)::decode(rd, re, cd, syn, st, pos);
        check_cond((st == STD_ECC_CE) && (cd == base_d) && (pos == int'(b)),
                   $sformatf("Single-bit %0d expected pos=%0d", b, b));
        drive_dut_word(rd, re);
      end
      idle_dut();
      check_cond(dut_mon.get_ce_count() == 64'd72,
                 "RTL pipeline must decode all 72 single-bit errors as CE");
      check_cond(inj.get_ce_injected() == 64'd72,
                 "Injector must count 72 single-bit injections");

      for (int unsigned k = 32'd32; k < 32'd104; k++) begin
        check_cond((dut_sub.items[k].status == STD_ECC_CE) &&
                   (dut_sub.items[k].corr_data === base_d),
                   $sformatf("Subscriber item %0d must recover exact base_d", k));
      end

      dbl_cnt = 32'd0;
      for (int unsigned i = 32'd0; i < 32'd50; i++) begin
        for (int unsigned s = 32'd1; s <= 32'd3; s++) begin
          logic [63:0] rd;
          logic [7:0]  re;
          inj.inject_double_bit(base_d, base_e, i, (i + s * 32'd7) % 32'd64, rd, re);
          drive_dut_word(rd, re);
          dbl_cnt++;
        end
      end
      for (int unsigned p = 32'd0; p < 32'd7; p++) begin
        for (int unsigned d = 32'd0; d < 32'd8; d++) begin
          logic [63:0] rd;
          logic [7:0]  re;
          inj.inject_double_bit(base_d, base_e, d * 32'd9, 32'd64 + p, rd, re);
          drive_dut_word(rd, re);
          dbl_cnt++;
        end
      end
      for (int unsigned p0 = 32'd0; p0 < 32'd7; p0++) begin
        for (int unsigned p1 = p0 + 32'd1; p1 < 32'd7; p1++) begin
          logic [63:0] rd;
          logic [7:0]  re;
          inj.inject_double_bit(base_d, base_e, 32'd64 + p0, 32'd64 + p1, rd, re);
          drive_dut_word(rd, re);
          dbl_cnt++;
        end
      end
      for (int unsigned d = 32'd0; d < 32'd26; d++) begin
        logic [63:0] rd;
        logic [7:0]  re;
        inj.inject_double_bit(base_d, base_e, d * 32'd2, 32'd71, rd, re);
        drive_dut_word(rd, re);
        dbl_cnt++;
      end
      for (int unsigned p = 32'd0; p < 32'd7; p++) begin
        logic [63:0] rd;
        logic [7:0]  re;
        inj.inject_double_bit(base_d, base_e, 32'd64 + p, 32'd71, rd, re);
        drive_dut_word(rd, re);
        dbl_cnt++;
      end
      drive_dut_word(base_d, base_e ^ 8'b0110_0100);
      idle_dut();

      check_cond(dbl_cnt == 32'd260, "Must stream 260 double-bit beats");
      check_cond(dut_mon.get_ue_count() == 64'd261,
                 "RTL pipeline must flag all 260 double-bit + 1 3-bit errors as UE");

      begin
        std_ecc_injector #(32'd64, 32'd8) inj_dup;
        inj_dup = std_ecc_injector#(32'd64, 32'd8)::type_id::create("inj_dup");
        inj.reset_stats();
        inj.set_seed(32'h5EED_ECC1);
        inj.set_rates(32'd120_000, 32'd60_000);
        inj_dup.set_seed(32'h5EED_ECC1);
        inj_dup.set_rates(32'd120_000, 32'd60_000);

        for (int unsigned i = 32'd0; i < 32'd500; i++) begin
          logic [63:0] d;
          logic [7:0]  e;
          logic [63:0] nd;
          logic [7:0]  ne;
          logic [63:0] nd2;
          logic [7:0]  ne2;
          d = 64'h1122_3344_5566_7700 + longint'(i);
          e = std_ecc_secded#(32'd64, 32'd8)::encode(d);
          inj.apply_rates(d, e, nd, ne);
          inj_dup.apply_rates(d, e, nd2, ne2);
          check_cond((nd === nd2) && (ne === ne2),
                     "Identical injector seeds must produce identical fault streams");
          drive_dut_word(nd, ne);
        end
        idle_dut();

        check_cond(inj.get_words_processed() == 64'd500, "Must process 500 words");
        check_cond(inj.get_ce_injected() > 64'd30, "PPM run must inject >30 CEs");
        check_cond(inj.get_ue_injected() > 64'd10, "PPM run must inject >10 UEs");
        check_cond(dut_mon.get_ce_count() == (64'd72 + inj.get_ce_injected()),
                   "Monitor CE count must match 72 + PPM CE injections");
        check_cond(dut_mon.get_ue_count() == (64'd261 + inj.get_ue_injected()),
                   "Monitor UE count must match 261 + PPM UE injections");
        check_cond(dut_mon.get_error_count() == 32'd0,
                   "RTL SECDED pipeline must produce 0 monitor errors");
      end

      begin
        std_ecc_item #(32'd64, 32'd8) cmp_item;
        cmp_item = std_ecc_item#(32'd64, 32'd8)::type_id::create("cmp_item");
        cmp_item.do_copy(dut_sub.items[0]);
        check_cond(cmp_item.compare(dut_sub.items[0]),
                   "std_ecc_item do_copy and do_compare must match");
        check_cond(cmp_item.convert2string() != "",
                   "std_ecc_item convert2string must return non-empty string");

        dut_valid    <= 1'b1;
        dut_raw_data <= base_d;
        dut_raw_ecc  <= base_e;
        @(posedge clk);
        dut_valid    <= 1'b0;
        rst_n        <= 1'b0;
        repeat (2) @(posedge clk);
        rst_n        <= 1'b1;
        @(posedge clk);
        check_cond(dut_mon.get_reset_count() == 32'd2,
                   "Warm mid-flight reset must flush pipeline and increment reset_count to 2");
        check_cond(dut_mon.get_error_count() == 32'd0,
                   "Warm mid-flight reset must not trigger false monitor errors");
      end
    endtask : verify_rtl_secded_exhaustively

    // Task: expect_fault
    //
    // Executes `expect_fault`.
    task expect_fault(
      string       err_id,
      logic [63:0] raw_d,
      logic [7:0]  raw_e,
      logic [63:0] corr_d,
      logic [7:0]  syn,
      logic        ce_f,
      logic        ue_f
    );
      catcher.arm        = 1'b1;
      catcher.expect_id  = err_id;
      catcher.caught_cnt = 0;
      flt_valid     <= 1'b1;
      flt_raw_data  <= raw_d;
      flt_raw_ecc   <= raw_e;
      flt_corr_data <= corr_d;
      flt_syndrome  <= syn;
      flt_ce_flag   <= ce_f;
      flt_ue_flag   <= ue_f;
      @(posedge clk);
      flt_valid     <= 1'b0;
      flt_ce_flag   <= 1'b0;
      flt_ue_flag   <= 1'b0;
      @(posedge clk);
      check_cond(catcher.caught_cnt == 1,
                 $sformatf("Fault injection must catch 1 %s error (got %0d)",
                           err_id, catcher.caught_cnt));
      catcher.arm = 1'b0;
    endtask : expect_fault

    // Task: verify_negative_fault_checks
    //
    // Executes `verify_negative_fault_checks`.
    task verify_negative_fault_checks();
      logic [63:0]     clean_d;
      logic [7:0]      clean_e;
      logic [63:0]     ce_d;
      logic [7:0]      ce_e;
      logic [63:0]     exp_corr;
      logic [7:0]      exp_syn;
      std_ecc_status_e exp_st;
      int              err_pos;

      clean_d = 64'h0123_4567_89AB_CDEF;
      clean_e = std_ecc_secded#(32'd64, 32'd8)::encode(clean_d);
      inj.inject_single_bit(clean_d, clean_e, 32'd5, ce_d, ce_e);
      std_ecc_secded#(32'd64, 32'd8)::decode(ce_d, ce_e, exp_corr, exp_syn, exp_st, err_pos);

      flt_mon.set_enabled(1'b1);

      expect_fault("STD_ECC_FLAG_MISMATCH",
                   ce_d, ce_e, exp_corr, exp_syn, 1'b0, 1'b0);

      expect_fault("STD_ECC_SYNDROME_MISMATCH",
                   ce_d, ce_e, exp_corr, exp_syn ^ 8'hFF, 1'b1, 1'b0);

      flt_mon.set_check_syndrome(1'b0);
      flt_valid     <= 1'b1;
      flt_raw_data  <= ce_d;
      flt_raw_ecc   <= ce_e;
      flt_corr_data <= exp_corr;
      flt_syndrome  <= exp_syn ^ 8'hFF;
      flt_ce_flag   <= 1'b1;
      flt_ue_flag   <= 1'b0;
      @(posedge clk);
      flt_valid     <= 1'b0;
      @(posedge clk);
      flt_mon.set_check_syndrome(1'b1);

      expect_fault("STD_ECC_CORR_MISMATCH",
                   ce_d, ce_e, ce_d, exp_syn, 1'b1, 1'b0);

      flt_mon.set_x_inject(1'b0, 1'b1, 1'b0);
      expect_fault("STD_ECC_CTRL_X",
                   clean_d, clean_e, clean_d, 8'h00, 1'b0, 1'b0);
      flt_mon.set_x_inject(1'b0, 1'b0, 1'b0);

      check_cond(flt_mon.get_error_count() == 32'd4,
                 "Fault monitor must accumulate exactly 4 injected errors");
      flt_mon.set_enabled(1'b0);
    endtask : verify_negative_fault_checks

    // Task: run_phase
    //
    // UVM `run_phase` hook.
    virtual task run_phase(uvm_phase phase);
      phase.raise_objection(this, "std_ecc verification");
      rst_n <= 1'b0;
      repeat (2) @(posedge clk);
      rst_n <= 1'b1;
      @(posedge clk);

      verify_crc_and_parity();
      verify_multi_width_secded();
      verify_rtl_secded_exhaustively();
      verify_negative_fault_checks();

      phase.drop_objection(this, "std_ecc verification complete");
    endtask : run_phase

    // Function: final_phase
    //
    // UVM `final_phase` hook.
    virtual function void final_phase(uvm_phase phase);
      uvm_report_server srv = uvm_report_server::get_server();
      super.final_phase(phase);
      if ((srv.get_severity_count(UVM_ERROR) == 0) &&
          (srv.get_severity_count(UVM_FATAL) == 0)) begin
        `uvm_info("STD_ECC_TEST", "UVM TEST PASSED", UVM_NONE)
      end else begin
        `uvm_fatal("STD_ECC_TEST", "UVM TEST FAILED")
      end
    endfunction : final_phase
  endclass : std_ecc_test

  initial begin
    run_test();
  end
endmodule : tb_top
