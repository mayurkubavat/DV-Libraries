//------------------------------------------------------------------------------
//
// CLASS: std_rv_sink_driver
//
// Reset-aware parameterized UVM backpressure responder driving `ready` on
// <std_rv_if #(T)> according to `m_cfg.ready_mode`.
//
// CONTRACT
//   * [rv.snk_rst] Drives `ready <= 1'b0` whenever `rst_n !== 1'b1` and resets
//     periodic/long stall phase counters on every reset episode.
//   * [rv.snk_modes] Supports `STD_RV_ALWAYS_READY` (`ready == 1'b1`),
//     `STD_RV_RANDOM_READY` (`ready_high_pct`% duty cycle),
//     `STD_RV_PERIODIC_STALL` (`stall_period` ready cycles followed by
//     `stall_len` stall cycles), and `STD_RV_LONG_STALL` (`stall_len` low-ready
//     cycles first to saturate upstream skid buffers, then `stall_period`
//     ready cycles).
//
//------------------------------------------------------------------------------

`ifndef STD_RV_SINK_DRIVER_SVH
`define STD_RV_SINK_DRIVER_SVH

//------------------------------------------------------------------------------
// Class: std_rv_sink_driver
//
// Active ready/valid sink responder modulating `ready` backpressure.
//------------------------------------------------------------------------------
class std_rv_sink_driver #(type T = logic [31:0]) extends uvm_component;

  `uvm_component_param_utils(std_rv_sink_driver #(T))

  typedef std_rv_cfg #(T) cfg_t;

  const static string type_name = "std_rv_sink_driver";

  protected std_rv_cfg #(T)    m_cfg;
  protected int unsigned       m_phase_idx = 32'd0;
  protected std_rv_ready_mode_e m_last_mode = STD_RV_ALWAYS_READY;

  // Function: new
  //
  // Creates a new sink responder component under ~parent~.
  function new(string name = "std_rv_sink_driver", uvm_component parent = null);
    super.new(name, parent);
  endfunction : new

  // Function: get_type_name
  //
  // Returns the canonical class type name `"std_rv_sink_driver"`.
  virtual function string get_type_name();
    return type_name;
  endfunction : get_type_name

  // Function: set_cfg
  //
  // Assigns configuration handle ~cfg~ directly prior to `run_phase`.
  virtual function void set_cfg(cfg_t cfg);
    m_cfg = cfg;
  endfunction : set_cfg

  // Function: get_cfg
  //
  // Returns the active <std_rv_cfg #(T)> handle used by this sink driver.
  extern virtual function cfg_t get_cfg();

  // Function: build_phase
  //
  // Resolves `cfg` from `uvm_config_db` when not pre-assigned and validates `vif`.
  extern virtual function void build_phase(uvm_phase phase);

  // Task: run_phase
  //
  // Drives `ready` synchronously per `ready_mode` and clears `ready` on `!rst_n`.
  extern virtual task run_phase(uvm_phase phase);

  extern protected function logic m_step_window(
    int unsigned first_len,
    int unsigned second_len,
    logic        first_val
  );
  extern protected function logic m_next_ready();

endclass : std_rv_sink_driver

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Returns the active configuration handle.
function std_rv_sink_driver::cfg_t std_rv_sink_driver::get_cfg();
  return m_cfg;
endfunction : get_cfg

// Retrieves and validates m_cfg and m_cfg.vif in build_phase.
function void std_rv_sink_driver::build_phase(uvm_phase phase);
  super.build_phase(phase);
  if (m_cfg == null) begin
    if (!uvm_config_db #(std_rv_cfg #(T))::get(this, "", STD_RV_CFG_FIELD, m_cfg)) begin
      uvm_report_fatal("STD_RV_CFG",
        $sformatf("[%s] Missing std_rv_cfg in uvm_config_db under field '%s'",
          get_full_name(), STD_RV_CFG_FIELD),
        UVM_NONE);
      return;
    end
  end
  if (m_cfg.vif == null) begin
    uvm_report_fatal("STD_RV_CFG",
      $sformatf("[%s] std_rv_cfg.vif is null", get_full_name()),
      UVM_NONE);
  end
endfunction : build_phase

// Advances a two-segment repeating duty-cycle window and returns current ready.
function logic std_rv_sink_driver::m_step_window(
  int unsigned first_len,
  int unsigned second_len,
  logic        first_val
);
  int unsigned total_win;
  logic        rdy;
  total_win   = first_len + second_len;
  rdy         = (m_phase_idx < first_len) ? first_val : ~first_val;
  m_phase_idx = ((m_phase_idx + 32'd1) >= total_win) ? 32'd0 : (m_phase_idx + 32'd1);
  return rdy;
endfunction : m_step_window

// Evaluates next cycle's ready value based on ready_mode and stall counters.
function logic std_rv_sink_driver::m_next_ready();
  if (m_cfg.ready_mode != m_last_mode) begin
    m_last_mode = m_cfg.ready_mode;
    m_phase_idx = 32'd0;
  end

  case (m_cfg.ready_mode)
    STD_RV_ALWAYS_READY: begin
      return 1'b1;
    end
    STD_RV_RANDOM_READY: begin
      if (m_cfg.ready_high_pct >= 32'd100) begin
        return 1'b1;
      end
      if (m_cfg.ready_high_pct == 32'd0) begin
        return 1'b0;
      end
      return ($urandom_range(32'd99, 32'd0) < m_cfg.ready_high_pct) ? 1'b1 : 1'b0;
    end
    STD_RV_PERIODIC_STALL: begin
      int unsigned eff_period;
      if (m_cfg.stall_len == 32'd0) begin
        return 1'b1;
      end
      eff_period = (m_cfg.stall_period > 32'd0) ? m_cfg.stall_period : 32'd8;
      return m_step_window(eff_period, m_cfg.stall_len, 1'b1);
    end
    STD_RV_LONG_STALL: begin
      int unsigned eff_long;
      int unsigned eff_accept;
      eff_long   = (m_cfg.stall_len > 32'd0) ? m_cfg.stall_len : 32'd16;
      eff_accept = (m_cfg.stall_period > 32'd0) ? m_cfg.stall_period : 32'd1;
      return m_step_window(eff_long, eff_accept, 1'b0);
    end
    default: begin
      return 1'b1;
    end
  endcase
endfunction : m_next_ready

// Drives ready low in reset and updates ready synchronously out of reset.
task std_rv_sink_driver::run_phase(uvm_phase phase);
  super.run_phase(phase);
  m_cfg.vif.ready <= 1'b0;
  m_last_mode     = m_cfg.ready_mode;

  forever begin
    if (m_cfg.vif.rst_n !== 1'b1) begin
      m_cfg.vif.ready <= 1'b0;
      m_phase_idx     = 32'd0;
      @(posedge m_cfg.vif.clk);
      continue;
    end

    m_cfg.vif.ready <= m_next_ready();
    @(posedge m_cfg.vif.clk or negedge m_cfg.vif.rst_n);
    if (m_cfg.vif.rst_n !== 1'b1) begin
      m_cfg.vif.ready <= 1'b0;
      m_phase_idx     = 32'd0;
    end
  end
endtask : run_phase

`endif // STD_RV_SINK_DRIVER_SVH
