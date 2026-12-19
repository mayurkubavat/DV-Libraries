`ifndef STD_UVM_PROBE_IF_SV
`define STD_UVM_PROBE_IF_SV

//------------------------------------------------------------------------------
//
// INTERFACE: std_uvm_probe_if
//
// Bindable SV-2012 whitebox probe interface connecting internal RTL signals,
// packed structs, or enums to <std_uvm_probe #(T)> and
// <std_uvm_probe_registry> with zero DPI-C and zero VPI (`+acc`) overhead.
//
// Example:
//| bind tpu_mxu_ctrl std_uvm_probe_if #(
//|   .T                (mxu_state_e),
//|   .TYPE_LABEL       ("mxu_state_e"),
//|   .CHECK_X          (1'b1),
//|   .MAX_STUCK_CYCLES (32'd4096)
//| ) u_state_prb (
//|   .clk   (clk),
//|   .rst_n (rst_n),
//|   .sig   (mxu_state_e'(state_q))
//| );
//
// CONTRACT
//   * [if.reg] Allocates and registers its per-instance <std_uvm_probe #(T)>
//     handle during static variable initialization under its `%m` instance path
//     before `build_phase`, using zero nested interface classes so multi-tile
//     binds remain strictly isolated across simulators.
//   * [if.rst] Tracks active-low `rst_n === 1'b0`, increments `reset_count` once
//     per reset assertion, clears dwell/stuck state, and re-arms the baseline.
//   * [if.edge] Fires the probe's transition event on the first post-reset
//     baseline edge (so `wait_value` wakes if reset exits directly into the
//     target value) and on every subsequent edge where `sig !== prev`.
//   * [if.guard] Optional `CHECK_X` reports `STD_UVM_PROBE_X` once per X/Z
//     episode while out of reset; optional `MAX_STUCK_CYCLES > 0` reports
//     `STD_UVM_PROBE_STUCK` once per dwell episode exceeding the cycle budget.
//
//------------------------------------------------------------------------------
interface std_uvm_probe_if #(
  type         T                = logic,
  parameter    string TYPE_LABEL = "",
  // uvmcheck:waive-next-line SV-DED-012
  parameter    bit CHECK_X       = 1'b0,
  // uvmcheck:waive-next-line SV-DED-012
  parameter    int unsigned MAX_STUCK_CYCLES = 32'd0
) (
  input logic clk,
  input logic rst_n,
  input T     sig
);
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_uvm_probe_pkg::*;

  T            m_sampled_prev;
  bit          m_need_baseline = 1'b1;
  bit          m_in_rst_seen   = 1'b0;
  bit          m_x_reported    = 1'b0;
  bit          m_stuck_fired   = 1'b0;
  int unsigned m_dwell_cycles  = 32'd0;

  // Allocates and registers this interface instance's typed probe at time 0.
  function automatic std_uvm_probe #(T) m_register();
    string             inst_path;
    std_uvm_probe #(T) p;
    inst_path = std_uvm_probe_scope($sformatf("%m"));
    p         = new(inst_path, TYPE_LABEL);
    void'(std_uvm_probe_registry::add(inst_path, p));
    return p;
  endfunction : m_register

  std_uvm_probe #(T) m_probe = m_register();

`ifndef STD_UVM_PROBE_OFF
  initial begin
    m_probe.sync_live(sig, (rst_n === 1'b0), $isunknown(sig));
    forever begin
      @(sig or rst_n);
      m_probe.sync_live(sig, (rst_n === 1'b0), $isunknown(sig));
    end
  end

  initial begin
    forever begin
      @(posedge clk);
      m_probe.record_tick(sig, (rst_n === 1'b0), $isunknown(sig));
      if (rst_n === 1'b0) begin
        if (!m_in_rst_seen && m_probe.is_enabled()) begin
          m_probe.record_reset();
        end
        m_in_rst_seen   = 1'b1;
        m_need_baseline = 1'b1;
        m_x_reported    = 1'b0;
        m_stuck_fired   = 1'b0;
        m_dwell_cycles  = 32'd0;
      end else if ((rst_n === 1'b1) && m_probe.is_enabled()) begin
        m_in_rst_seen = 1'b0;
        if ($isunknown(sig)) begin
          m_probe.record_x();
          if (CHECK_X && !m_x_reported) begin
            m_x_reported = 1'b1;
            uvm_report_error("STD_UVM_PROBE_X",
              $sformatf("Probe '%s' sampled X/Z at cycle %0d",
                m_probe.get_path(), m_probe.get_cycle()),
              UVM_NONE);
          end
        end else begin
          m_x_reported = 1'b0;
        end

        if (m_need_baseline) begin
          m_probe.record_baseline(sig);
          m_sampled_prev  = sig;
          m_need_baseline = 1'b0;
          m_dwell_cycles  = 32'd0;
          m_stuck_fired   = 1'b0;
        end else if (sig !== m_sampled_prev) begin
          m_probe.record_transition(m_sampled_prev, sig);
          m_sampled_prev = sig;
          m_dwell_cycles = 32'd0;
          m_stuck_fired  = 1'b0;
        end else begin
          m_probe.record_steady();
          m_dwell_cycles++;
          if ((MAX_STUCK_CYCLES > 32'd0) && !m_stuck_fired &&
              (m_dwell_cycles > MAX_STUCK_CYCLES)) begin
            m_stuck_fired = 1'b1;
            uvm_report_error("STD_UVM_PROBE_STUCK",
              $sformatf("Probe '%s' unchanged for > %0d cycles at cycle %0d (val=%s)",
                m_probe.get_path(), MAX_STUCK_CYCLES, m_probe.get_cycle(),
                m_probe.format_value()),
              UVM_NONE);
          end
        end
      end
    end
  end
`endif // STD_UVM_PROBE_OFF

endinterface : std_uvm_probe_if

`endif // STD_UVM_PROBE_IF_SV
