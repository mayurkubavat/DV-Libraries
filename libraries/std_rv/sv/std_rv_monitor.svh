//------------------------------------------------------------------------------
//
// CLASS: std_rv_monitor
//
// Passive parameterized ready/valid UVM monitor broadcasting accepted
// <std_rv_item #(T)> beats on `ap`, enforcing protocol stability/unknown/stall
// checks, pinging <std_uvm_heartbeat>, and tracking transfer/stall telemetry.
//
// CONTRACT
//   * [rv.mon_ap] Writes a new <std_rv_item #(T)> to `ap` on every `@(posedge clk)`
//     where `rst_n === 1'b1`, `valid === 1'b1`, and `ready === 1'b1`, recording
//     `payload`, preceding idle `pre_bubbles`, `stall_cycles`, and `accept_cycle`.
//   * [rv.mon_stable] When `checks_en` is set out of reset, reports
//     `STD_RV_STABLE` `UVM_ERROR` if `valid` deasserts or `data` mutates (`!==`)
//     on the cycle following a stalled beat (`valid && !ready`).
//   * [rv.mon_x] When `checks_en` is set out of reset, reports `STD_RV_X`
//     `UVM_ERROR` once per unknown episode on `valid`, `ready`, or `data` while
//     `valid === 1'b1` (`data` may be X/Z while `valid === 1'b0`); <set_x_inject>
//     enables deterministic unknown-fault injection on two-state simulators.
//   * [rv.mon_stall] When `checks_en` is set and `max_stall_cycles > 0`, reports
//     `STD_RV_MAX_STALL` `UVM_ERROR` once per stall episode whose consecutive
//     `valid && !ready` cycle count exceeds `max_stall_cycles`.
//   * [rv.mon_hb] Calls `std_uvm_heartbeat::ping(this, "std_rv beat")` on every
//     accepted beat when `m_cfg.ping_heartbeat_en` is enabled.
//
//------------------------------------------------------------------------------

`ifndef STD_RV_MONITOR_SVH
`define STD_RV_MONITOR_SVH

//------------------------------------------------------------------------------
// Class: std_rv_monitor
//
// Passive ready/valid protocol monitor, checker, and telemetry collector.
//------------------------------------------------------------------------------
class std_rv_monitor #(type T = logic [31:0]) extends uvm_monitor;

  `uvm_component_param_utils(std_rv_monitor #(T))

  typedef std_rv_cfg #(T) cfg_t;

  const static string type_name = "std_rv_monitor";

  uvm_analysis_port #(std_rv_item #(T)) ap;

  protected std_rv_cfg #(T)  m_cfg;
  protected longint unsigned m_cycle             = 64'd0;
  protected longint unsigned m_transfer_count    = 64'd0;
  protected longint unsigned m_stall_cycle_count = 64'd0;
  protected longint unsigned m_idle_cycle_count  = 64'd0;
  protected longint unsigned m_reset_count       = 64'd0;
  protected int unsigned     m_max_stall_seen    = 32'd0;

  protected bit              m_in_rst_seen       = 1'b0;
  protected bit              m_pending_stall     = 1'b0;
  protected T                m_held_data;
  protected int unsigned     m_cur_stall_cycles  = 32'd0;
  protected int unsigned     m_cur_idle_cycles   = 32'd0;
  protected bit              m_max_stall_fired   = 1'b0;
  protected bit              m_x_fired           = 1'b0;
  protected bit              m_inj_valid_x       = 1'b0;
  protected bit              m_inj_ready_x       = 1'b0;
  protected bit              m_inj_data_x        = 1'b0;

  // Function: new
  //
  // Creates a passive ready/valid monitor component under ~parent~.
  function new(string name = "std_rv_monitor", uvm_component parent = null);
    super.new(name, parent);
  endfunction : new

  // Function: get_type_name
  //
  // Returns the canonical class type name `"std_rv_monitor"`.
  virtual function string get_type_name();
    return type_name;
  endfunction : get_type_name

  // Function: set_cfg
  //
  // Assigns configuration handle ~cfg~ directly prior to `run_phase`.
  virtual function void set_cfg(cfg_t cfg);
    m_cfg = cfg;
  endfunction : set_cfg

  // Function: set_x_inject
  //
  // Injects synthetic unknown status onto `valid`, `ready`, or `data` so
  // two-state simulators can exercise `STD_RV_X` checking deterministically.
  extern virtual function void set_x_inject(
    bit valid_x,
    bit ready_x,
    bit data_x
  );

  // Function: get_cfg
  //
  // Returns the active <std_rv_cfg #(T)> handle used by this monitor.
  extern virtual function cfg_t get_cfg();

  // Function: get_cycle
  //
  // Returns total rising clock edges sampled since `run_phase` started.
  extern virtual function longint unsigned get_cycle();

  // Function: get_transfer_count
  //
  // Returns total accepted ready/valid beats observed out of reset.
  extern virtual function longint unsigned get_transfer_count();

  // Function: get_stall_cycle_count
  //
  // Returns cumulative cycles with `valid === 1'b1 && ready !== 1'b1` out of reset.
  extern virtual function longint unsigned get_stall_cycle_count();

  // Function: get_idle_cycle_count
  //
  // Returns cumulative post-reset cycles where `valid !== 1'b1`.
  extern virtual function longint unsigned get_idle_cycle_count();

  // Function: get_max_stall_seen
  //
  // Returns peak consecutive backpressure stall cycles observed on any beat.
  extern virtual function int unsigned get_max_stall_seen();

  // Function: get_reset_count
  //
  // Returns total active-low `rst_n === 1'b0` reset episodes observed.
  extern virtual function longint unsigned get_reset_count();

  // Function: build_phase
  //
  // Constructs `ap` and resolves `cfg` from `uvm_config_db` when needed.
  extern virtual function void build_phase(uvm_phase phase);

  // Task: run_phase
  //
  // Passively samples `@(posedge clk)`, enforces protocol checks, and writes `ap`.
  extern virtual task run_phase(uvm_phase phase);

  // Function: report_phase
  //
  // Emits a concise transfer, stall, and reset summary at `UVM_HIGH`.
  extern virtual function void report_phase(uvm_phase phase);

  extern protected function void m_clear_tracking();
  extern protected function void m_check_protocol(logic v, logic r, T d);
  extern protected function void m_sample_active_edge();

endclass : std_rv_monitor

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Returns the active configuration handle.
function std_rv_monitor::cfg_t std_rv_monitor::get_cfg();
  return m_cfg;
endfunction : get_cfg

// Sets synthetic unknown-injection flags for two-state simulator testing.
function void std_rv_monitor::set_x_inject(
  bit valid_x,
  bit ready_x,
  bit data_x
);
  m_inj_valid_x = valid_x;
  m_inj_ready_x = ready_x;
  m_inj_data_x  = data_x;
endfunction : set_x_inject

// Returns total rising clock edges sampled.
function longint unsigned std_rv_monitor::get_cycle();
  return m_cycle;
endfunction : get_cycle

// Returns total accepted beats observed out of reset.
function longint unsigned std_rv_monitor::get_transfer_count();
  return m_transfer_count;
endfunction : get_transfer_count

// Returns cumulative stalled cycles observed out of reset.
function longint unsigned std_rv_monitor::get_stall_cycle_count();
  return m_stall_cycle_count;
endfunction : get_stall_cycle_count

// Returns cumulative idle cycles observed out of reset.
function longint unsigned std_rv_monitor::get_idle_cycle_count();
  return m_idle_cycle_count;
endfunction : get_idle_cycle_count

// Returns maximum consecutive stall cycles observed.
function int unsigned std_rv_monitor::get_max_stall_seen();
  return m_max_stall_seen;
endfunction : get_max_stall_seen

// Returns total active-low reset episodes observed.
function longint unsigned std_rv_monitor::get_reset_count();
  return m_reset_count;
endfunction : get_reset_count

// Constructs analysis port and validates configuration handle and vif.
function void std_rv_monitor::build_phase(uvm_phase phase);
  super.build_phase(phase);
  ap = new("ap", this);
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

// Clears per-beat stability, stall, and unknown tracking flags on reset.
function void std_rv_monitor::m_clear_tracking();
  T zero_d;
  m_pending_stall    = 1'b0;
  m_held_data        = zero_d;
  m_cur_stall_cycles = 32'd0;
  m_cur_idle_cycles  = 32'd0;
  m_max_stall_fired  = 1'b0;
  m_x_fired          = 1'b0;
endfunction : m_clear_tracking

// Checks X/Z rules and held-beat valid/data stability when checks_en is enabled.
function void std_rv_monitor::m_check_protocol(logic v, logic r, T d);
  bit v_unk;
  bit r_unk;
  bit d_unk;
  bit has_x;
  v_unk = $isunknown(v) || m_inj_valid_x;
  r_unk = $isunknown(r) || m_inj_ready_x;
  d_unk = $isunknown(d) || m_inj_data_x;
  has_x = v_unk || r_unk || ((v === 1'b1) && d_unk);
  if (has_x) begin
    if (!m_x_fired) begin
      m_x_fired = 1'b1;
      uvm_report_error("STD_RV_X",
        $sformatf("[%s] Unknown (X/Z) detected at cycle %0d (v_unk=%0b r_unk=%0b d_unk=%0b)",
          get_full_name(), m_cycle, v_unk, r_unk, d_unk),
        UVM_NONE);
    end
  end else begin
    m_x_fired = 1'b0;
  end

  if (!m_pending_stall) begin
    return;
  end
  if (v !== 1'b1) begin
    uvm_report_error("STD_RV_STABLE",
      $sformatf("[%s] valid dropped before ready handshake at cycle %0d (held data='h%0h)",
        get_full_name(), m_cycle, m_held_data),
      UVM_NONE);
  end else if (d !== m_held_data) begin
    uvm_report_error("STD_RV_STABLE",
      $sformatf("[%s] data mutated while stalled at cycle %0d (prev='h%0h cur='h%0h)",
        get_full_name(), m_cycle, m_held_data, d),
      UVM_NONE);
  end
endfunction : m_check_protocol

// Evaluates protocol rules and records transfer/stall state on a post-reset edge.
function void std_rv_monitor::m_sample_active_edge();
  logic v;
  logic r;
  T     d;

  v = m_cfg.vif.valid;
  r = m_cfg.vif.ready;
  d = m_cfg.vif.data;

  if (m_cfg.checks_en) begin
    m_check_protocol(v, r, d);
  end

  if ((v === 1'b1) && (r === 1'b1)) begin
    std_rv_item #(T) item;
    m_transfer_count++;
    item              = std_rv_item#(T)::type_id::create("item");
    item.payload      = d;
    item.pre_bubbles  = m_cur_idle_cycles;
    item.stall_cycles = m_cur_stall_cycles;
    item.accept_cycle = m_cycle;
    ap.write(item);
    if (m_cfg.ping_heartbeat_en) begin
      std_uvm_heartbeat::ping(this, "std_rv beat");
    end
    m_pending_stall    = 1'b0;
    m_cur_stall_cycles = 32'd0;
    m_cur_idle_cycles  = 32'd0;
    m_max_stall_fired  = 1'b0;
  end else if ((v === 1'b1) && (r !== 1'b1)) begin
    m_stall_cycle_count++;
    m_cur_stall_cycles++;
    if (m_cur_stall_cycles > m_max_stall_seen) begin
      m_max_stall_seen = m_cur_stall_cycles;
    end
    m_pending_stall = 1'b1;
    m_held_data     = d;
    if (m_cfg.checks_en && (m_cfg.max_stall_cycles > 32'd0) &&
        !m_max_stall_fired && (m_cur_stall_cycles > m_cfg.max_stall_cycles)) begin
      m_max_stall_fired = 1'b1;
      uvm_report_error("STD_RV_MAX_STALL",
        $sformatf("[%s] Stall (%0d cycles) exceeded max_stall_cycles (%0d) at cycle %0d",
          get_full_name(), m_cur_stall_cycles, m_cfg.max_stall_cycles, m_cycle),
        UVM_NONE);
    end
  end else begin
    m_idle_cycle_count++;
    m_cur_idle_cycles++;
    m_pending_stall    = 1'b0;
    m_cur_stall_cycles = 32'd0;
    m_max_stall_fired  = 1'b0;
  end
endfunction : m_sample_active_edge

// Samples rising clock edges and dispatches reset vs active-edge handling.
task std_rv_monitor::run_phase(uvm_phase phase);
  super.run_phase(phase);
  m_clear_tracking();

  forever begin
    @(posedge m_cfg.vif.clk);
    m_cycle++;
    if (m_cfg.vif.rst_n === 1'b0) begin
      if (!m_in_rst_seen) begin
        m_reset_count++;
        m_in_rst_seen = 1'b1;
      end
      m_clear_tracking();
    end else if (m_cfg.vif.rst_n === 1'b1) begin
      m_in_rst_seen = 1'b0;
      m_sample_active_edge();
    end else begin
      m_clear_tracking();
    end
  end
endtask : run_phase

// Logs end-of-test monitor telemetry at UVM_HIGH verbosity.
function void std_rv_monitor::report_phase(uvm_phase phase);
  super.report_phase(phase);
  if (uvm_report_enabled(UVM_HIGH, UVM_INFO, "STD_RV_MON") != 0) begin
    uvm_report_info("STD_RV_MON",
      $sformatf("[%s] cycles=%0d transfers=%0d stalls=%0d max_stall=%0d idles=%0d resets=%0d",
        get_full_name(), m_cycle, m_transfer_count, m_stall_cycle_count,
        m_max_stall_seen, m_idle_cycle_count, m_reset_count),
      UVM_HIGH);
  end
endfunction : report_phase

`endif // STD_RV_MONITOR_SVH
