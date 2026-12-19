//------------------------------------------------------------------------------
// File: std_credit_if.sv
// Project: std_credit
// Description: Pin-level instantiable/bindable cycle-accurate credit checker.
//------------------------------------------------------------------------------
//
// INTERFACE: std_credit_if
//
// Cycle-accurate RTL/UVM credit protocol checker interface. Operates standalone
// in pure RTL benches (reporting failures via ~$error~) or inside UVM benches
// when compiled with ~+define+STD_CREDIT_UVM~ (reporting via ~uvm_report_error~).
// Sampling compiles out cleanly when ~+define+STD_CREDIT_OFF~ is defined.
//
//| std_credit_if #(
//|   .MAX_CREDITS       (16),
//|   .INIT_CREDITS      (16),
//|   .MIN_RET_CYCLES    (4),
//|   .MAX_STARVE_CYCLES (64)
//| ) u_crd_chk (
//|   .clk            (clk),
//|   .rst_n          (rst_n),
//|   .consume_vld    (tx_vld),
//|   .consume_cnt    (tx_crd_cnt),
//|   .return_vld     (rx_crd_ret_vld),
//|   .return_cnt     (rx_crd_ret_cnt),
//|   .tx_req_pending (tx_pending),
//|   .init_done      (crd_init_done)
//| );
//
// CONTRACT
//   * [credit.if_rst] Active-low ~rst_n~ clears in-flight return latency queues,
//     resets starvation counters, increments ~reset_count~, and seeds ~avail~
//     to ~INIT_CREDITS~ (or 0 when ~DYNAMIC_INIT~ = 1).
//   * [credit.if_dyn] When ~DYNAMIC_INIT~ = 1, ~return_vld~ pulses while
//     ~!init_done~ advertise initial credits up to ~MAX_CREDITS~; ~consume_vld~
//     before ~init_done~ is a protocol error.
//   * [credit.if_bounds] Checks cycle-accurate credit underflow, overflow,
//     minimum return latency (~MIN_RET_CYCLES~), and TX starvation
//     (~MAX_STARVE_CYCLES~, disabled when 0).
//   * [credit.if_eot] <check_eot> verifies zero unreturned credits at EOT and,
//     when ~CHECK_EXHAUST_WITNESS~ = 1, verifies ~get_min_avail() == 0~.
//------------------------------------------------------------------------------

`ifndef STD_CREDIT_IF_SV
`define STD_CREDIT_IF_SV

// Interface: std_credit_if
//
// Parameterized pin-level credit flow-control protocol checker and telemetry probe.
interface std_credit_if #(
  parameter int unsigned MAX_CREDITS           = 32'd32,
  parameter int unsigned INIT_CREDITS          = 32'd32,
  parameter bit          DYNAMIC_INIT          = 1'b0,
  parameter int unsigned STEP_W                = 32'd4,
  parameter int unsigned MIN_RET_CYCLES        = 32'd0,
  parameter int unsigned MAX_STARVE_CYCLES     = 32'd1024,
  parameter bit          CHECK_EXHAUST_WITNESS = 1'b0
) (
  input logic              clk,
  input logic              rst_n,
  input logic              consume_vld,
  input logic [STEP_W-1:0] consume_cnt,
  input logic              return_vld,
  input logic [STEP_W-1:0] return_cnt,
  input logic              tx_req_pending,
  input logic              init_done
);
  timeunit 1ns;
  timeprecision 1ps;

`ifdef STD_CREDIT_UVM
  import uvm_pkg::*;
`endif

  typedef int unsigned     crd_u32_t;
  typedef longint unsigned crd_u64_t;

  typedef enum logic [1:0] {
    IF_CRD_UNINIT      = 2'd0,
    IF_CRD_ADVERTISING = 2'd1,
    IF_CRD_ACTIVE      = 2'd2,
    IF_CRD_DRAINING    = 2'd3
  } crd_if_state_e;

  crd_if_state_e m_state           = IF_CRD_UNINIT;
  int unsigned   m_avail           = DYNAMIC_INIT ? 32'd0 : INIT_CREDITS;
  int unsigned   m_in_use          = 32'd0;
  int unsigned   m_granted         = DYNAMIC_INIT ? 32'd0 : INIT_CREDITS;
  int unsigned   m_min_avail       = DYNAMIC_INIT ? MAX_CREDITS : INIT_CREDITS;
  int unsigned   m_starve_cycles   = 32'd0;
  int unsigned   m_max_starve_seen = 32'd0;
  int unsigned   m_reset_count     = 32'd0;
  int unsigned   m_rtl_error_count = 32'd0;
  int unsigned   m_eot_error_count = 32'd0;
  crd_u64_t      m_cycle           = 64'd0;
  crd_u64_t      m_total_consumed  = 64'd0;
  crd_u64_t      m_total_returned  = 64'd0;
  bit            m_in_reset        = 1'b0;
  crd_u64_t      m_ret_due_q[$]    = {};

  function automatic void m_emit_err(input string msg);
`ifdef STD_CREDIT_UVM
    uvm_report_error("STD_CREDIT", msg, UVM_NONE, `__FILE__, `__LINE__);
`else
    $error("[STD_CREDIT] (%m) %s", msg);
`endif
  endfunction : m_emit_err

`ifndef STD_CREDIT_OFF
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      if (!m_in_reset) begin
        m_reset_count <= m_reset_count + 32'd1;
        m_in_reset <= 1'b1;
      end
      m_ret_due_q.delete();
      m_starve_cycles = 32'd0;
      m_in_use = 32'd0;
      if (DYNAMIC_INIT) begin
        m_state = IF_CRD_ADVERTISING;
        m_granted = 32'd0;
        m_avail = 32'd0;
        m_min_avail = MAX_CREDITS;
      end else begin
        m_state = IF_CRD_ACTIVE;
        m_granted = INIT_CREDITS;
        m_avail = INIT_CREDITS;
        if (INIT_CREDITS < m_min_avail) begin
          m_min_avail = INIT_CREDITS;
        end
      end
    end else begin
      int unsigned con_n;
      int unsigned ret_n;
      m_in_reset <= 1'b0;
      m_cycle = m_cycle + 64'd1;
      con_n = (consume_vld === 1'b1) ? crd_u32_t'(consume_cnt) : 32'd0;
      ret_n = (return_vld === 1'b1) ? crd_u32_t'(return_cnt) : 32'd0;

      if (DYNAMIC_INIT && (init_done !== 1'b1)) begin
        m_state = IF_CRD_ADVERTISING;
        m_starve_cycles = 32'd0;
        if (con_n > 32'd0) begin
          m_rtl_error_count++;
          m_emit_err($sformatf(
            "%m Credit consume before init_done at cycle %0d (consume_cnt=%0d)",
            m_cycle, con_n));
        end
        if (ret_n > 32'd0) begin
          if ((m_granted + ret_n) > MAX_CREDITS) begin
            m_rtl_error_count++;
            m_emit_err($sformatf(
              "%m Credit advertisement overflow at cycle %0d: ret=%0d + granted=%0d > max=%0d",
              m_cycle, ret_n, m_granted, MAX_CREDITS));
          end else begin
            m_granted += ret_n;
            m_avail += ret_n;
          end
        end
      end else begin
        bit bypass_order;
        if (m_state != IF_CRD_ACTIVE) begin
          m_state = IF_CRD_ACTIVE;
          if (m_avail < m_min_avail) begin
            m_min_avail = m_avail;
          end
        end

        bypass_order = (con_n > 32'd0) && (ret_n > 32'd0) && (con_n > m_avail);
        if ((init_done !== 1'b1) && (con_n > 32'd0)) begin
          m_rtl_error_count++;
          m_emit_err($sformatf(
            "%m Credit consume before init_done at cycle %0d (consume_cnt=%0d)",
            m_cycle, con_n));
          con_n = 32'd0;
        end

        for (int unsigned pass = 32'd0; pass < 32'd2; pass++) begin
          bit do_ret;
          do_ret = bypass_order ? (pass == 32'd0) : (pass == 32'd1);
          if (do_ret && (ret_n > 32'd0)) begin
            if ((ret_n > m_in_use) || ((m_avail + ret_n) > m_granted)) begin
              m_rtl_error_count++;
              m_emit_err($sformatf(
                "%m Credit overflow at cycle %0d: return_cnt=%0d with in_use=%0d, avail=%0d, granted=%0d",
                m_cycle, ret_n, m_in_use, m_avail, m_granted));
            end else begin
              bit early_err;
              crd_u64_t first_due;
              early_err = 1'b0;
              first_due = 64'd0;
              for (int unsigned k = 32'd0; k < ret_n; k++) begin
                if (m_ret_due_q.size() > 0) begin
                  crd_u64_t due_item;
                  due_item = m_ret_due_q.pop_front();
                  if ((!early_err) && (m_cycle < due_item)) begin
                    early_err = 1'b1;
                    first_due = due_item;
                  end
                end
              end
              m_in_use -= ret_n;
              m_avail += ret_n;
              m_total_returned += crd_u64_t'(ret_n);
              if (early_err) begin
                m_rtl_error_count++;
                m_emit_err($sformatf(
                  "%m Premature credit return at cycle %0d: earliest legal=%0d (MIN_RET_CYCLES=%0d)",
                  m_cycle, first_due, MIN_RET_CYCLES));
              end
            end
          end else if ((!do_ret) && (con_n > 32'd0)) begin
            if (con_n > m_avail) begin
              m_rtl_error_count++;
              m_emit_err($sformatf(
                "%m Credit underflow at cycle %0d: consume_cnt=%0d > avail=%0d (in_use=%0d, max=%0d)",
                m_cycle, con_n, m_avail, m_in_use, MAX_CREDITS));
            end else begin
              crd_u64_t due_cyc;
              m_avail -= con_n;
              m_in_use += con_n;
              m_total_consumed += crd_u64_t'(con_n);
              if (m_avail < m_min_avail) begin
                m_min_avail = m_avail;
              end
              due_cyc = m_cycle + crd_u64_t'(MIN_RET_CYCLES);
              for (int unsigned k = 32'd0; k < con_n; k++) begin
                m_ret_due_q.push_back(due_cyc);
              end
            end
          end
        end

        if ((tx_req_pending === 1'b1) && (con_n == 32'd0) && (init_done === 1'b1)) begin
          m_starve_cycles++;
          if (m_starve_cycles > m_max_starve_seen) begin
            m_max_starve_seen = m_starve_cycles;
          end
          if ((MAX_STARVE_CYCLES > 32'd0) && (m_starve_cycles == (MAX_STARVE_CYCLES + 32'd1))) begin
            m_rtl_error_count++;
            m_emit_err($sformatf(
              "%m Credit starvation at cycle %0d: stalled %0d cycles (> MAX_STARVE_CYCLES=%0d)",
              m_cycle, m_starve_cycles, MAX_STARVE_CYCLES));
          end
        end else begin
          m_starve_cycles = 32'd0;
        end
      end
    end
  end
`endif

  // Function: check_eot
  //
  // Verifies end-of-test invariants for this interface instance using optional
  // label ~scope~: reports an error if ~m_in_use != 0~ (credit leak) or if
  // ~CHECK_EXHAUST_WITNESS~ is set while <get_min_avail> > 0 (vacuity).
  function automatic bit check_eot(input string scope = "");
    bit ok;
    string tag;
    ok = 1'b1;
`ifndef STD_CREDIT_OFF
    tag = (scope.len() > 0) ? scope : $sformatf("%m");
    if (m_in_use != 32'd0) begin
      m_eot_error_count++;
      m_emit_err($sformatf(
        "[%s] EOT credit leak: in_use=%0d unreturned credits (avail=%0d, granted=%0d, max=%0d)",
        tag, m_in_use, m_avail, m_granted, MAX_CREDITS));
      ok = 1'b0;
    end
    if (CHECK_EXHAUST_WITNESS && (m_min_avail > 32'd0)) begin
      m_eot_error_count++;
      m_emit_err($sformatf(
        "[%s] EOT credit vacuity: never exhausted (min_avail=%0d, max=%0d, consumed=%0d)",
        tag, m_min_avail, MAX_CREDITS, m_total_consumed));
      ok = 1'b0;
    end
`endif
    return ok;
  endfunction : check_eot

  // Function: get_min_avail
  //
  // Returns the minimum available credit count observed during active operation.
  function automatic int unsigned get_min_avail();
    return m_min_avail;
  endfunction : get_min_avail

  // Function: get_avail
  //
  // Returns the current available credit count.
  function automatic int unsigned get_avail();
    return m_avail;
  endfunction : get_avail

  // Function: get_in_use
  //
  // Returns the current in-flight unreturned credit count.
  function automatic int unsigned get_in_use();
    return m_in_use;
  endfunction : get_in_use

  // Function: get_total_consumed
  //
  // Returns cumulative credits consumed across simulation.
  function automatic crd_u64_t get_total_consumed();
    return m_total_consumed;
  endfunction : get_total_consumed

  // Function: get_total_returned
  //
  // Returns cumulative credits returned across simulation.
  function automatic crd_u64_t get_total_returned();
    return m_total_returned;
  endfunction : get_total_returned

  // Function: get_reset_count
  //
  // Returns the number of active-low ~rst_n~ reset episodes observed.
  function automatic int unsigned get_reset_count();
    return m_reset_count;
  endfunction : get_reset_count

  // Function: get_error_count
  //
  // Returns total cycle-level protocol errors plus EOT errors observed.
  function automatic int unsigned get_error_count();
    return m_rtl_error_count + m_eot_error_count;
  endfunction : get_error_count

endinterface : std_credit_if

`endif
