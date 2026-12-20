//------------------------------------------------------------------------------
//
// CLASS: std_fifo_monitor
//
// Passive UVM monitor for synchronous FIFOs connected via
// <std_fifo_if #(T, DEPTH)>. Verifies overflow, underflow, occupancy
// flags (`full`, `empty`, optional `count`, optional `almost_full` /
// `almost_empty`), FWFT and registered read data integrity against
// <std_fifo_ref #(T, DEPTH)>, end-of-test drain completeness, and broadcasts
// <std_fifo_item #(T)> items on `ap`.
//
// Example:
//| std_fifo_monitor #(logic [31:0], 8) mon;
//| mon = std_fifo_monitor #(logic [31:0], 8)::type_id::create("mon", this);
//| mon.set_mode(STD_FIFO_FWFT);
//| mon.set_allow_empty_bypass(1'b1);
//| mon.set_watermarks(1'b1, 6, 2);
//
// CONTRACT
//   * [mon.overflow] Reports `STD_FIFO_OVERFLOW` `UVM_ERROR` out of reset when
//     `vif.push === 1'b1` while full and `!(allow_full_push_pop && vif.pop === 1'b1)`.
//   * [mon.underflow] Reports `STD_FIFO_UNDERFLOW` `UVM_ERROR` out of reset
//     when `vif.pop === 1'b1` while empty and `!(allow_empty_bypass && vif.push === 1'b1)`.
//   * [mon.flags] Reports `STD_FIFO_FLAG_MISMATCH` `UVM_ERROR` out of reset on
//     any cycle where `vif.full !== exp_full`, `vif.empty !== exp_empty`,
//     enabled `vif.count !== exp_count`, or enabled `vif.almost_full` /
//     `vif.almost_empty` disagrees with <std_fifo_ref #(T, DEPTH)>.
//   * [mon.data] Reports `STD_FIFO_DATA_MISMATCH` `UVM_ERROR` when
//     `vif.pop_data !== exp_data` (on the accepted `pop` cycle for
//     `STD_FIFO_FWFT` including cut-through bypass; 1 cycle after an accepted
//     `pop` for `STD_FIFO_REGISTERED`, canceled if `rst_n === 1'b0` asserts on
//     that next cycle).
//   * [mon.eot] In `check_phase`, reports `STD_FIFO_EOT_LEAK` `UVM_ERROR` if
//     enabled and `m_check_eot_empty && (m_ref.get_occupancy() > 0)`.
//   * [mon.ap] Broadcasts a <std_fifo_item #(T)> on `ap` for every popped item
//     and logs cumulative telemetry in `report_phase` under ID `"STD_FIFO"`.
//
//------------------------------------------------------------------------------

`ifndef STD_FIFO_MONITOR_SVH
`define STD_FIFO_MONITOR_SVH

//------------------------------------------------------------------------------
// Class: std_fifo_monitor
//
// Passive UVM FIFO protocol monitor, data integrity checker, and logger.
//------------------------------------------------------------------------------
class std_fifo_monitor #(
  type         T     = logic [31:0],
  int unsigned DEPTH = 32'd16
) extends uvm_monitor;

  `uvm_component_param_utils(std_fifo_monitor #(T, DEPTH))

  localparam int unsigned CNT_W = $clog2(DEPTH + 1);

  typedef T                                value_t;
  typedef virtual std_fifo_if #(T, DEPTH)  vif_t;
  typedef std_fifo_ref #(T, DEPTH)         ref_t;
  typedef ref_t::step_res_t                step_res_t;
  typedef std_fifo_item #(T)               item_t;

  virtual std_fifo_if #(T, DEPTH) vif;
  uvm_analysis_port #(item_t) ap;

  protected ref_t            m_ref;
  protected std_fifo_mode_e  m_mode             = STD_FIFO_FWFT;
  protected bit              m_enabled          = 1'b1;
  protected bit              m_check_count      = 1'b1;
  protected bit              m_check_watermarks = 1'b0;
  protected bit              m_check_eot_empty  = 1'b1;
  protected bit              m_in_rst_seen      = 1'b0;
  protected longint unsigned m_cycle            = 64'd0;
  protected int unsigned     m_reset_count      = 32'd0;
  protected int unsigned     m_error_count      = 32'd0;
  protected std_fifo_stat_t  m_stats;

  protected bit              m_pend_rd_valid    = 1'b0;
  protected value_t          m_pend_rd_data;
  protected longint unsigned m_pend_push_cycle  = 64'd0;
  protected longint unsigned m_pend_pop_cycle   = 64'd0;
  protected int unsigned     m_pend_residency   = 32'd0;
  protected bit              m_pend_was_bypass  = 1'b0;

  // Function: new
  //
  // Creates a FIFO monitor component named ~name~ under ~parent~ with an
  // internal <std_fifo_ref #(T, DEPTH)> golden model.
  extern function new(string name = "std_fifo_monitor", uvm_component parent = null);

  // Function: build_phase
  //
  // Constructs `ap` and resolves `vif` from `uvm_config_db` when not preset.
  extern virtual function void build_phase(uvm_phase phase);

  // Task: run_phase
  //
  // Samples `vif` on every `@(posedge vif.clk)` and runs FIFO checks.
  extern virtual task run_phase(uvm_phase phase);

  // Function: check_phase
  //
  // Verifies end-of-test FIFO emptiness when `m_check_eot_empty` is enabled.
  extern virtual function void check_phase(uvm_phase phase);

  // Function: report_phase
  //
  // Logs cumulative FIFO occupancy, corner-case, and error telemetry under
  // ID `"STD_FIFO"`.
  extern virtual function void report_phase(uvm_phase phase);

  // Function: set_vif
  //
  // Binds virtual interface handle ~v~ directly to this monitor.
  extern virtual function void set_vif(vif_t v);

  // Function: set_enabled
  //
  // Enables or disables sampling and clears transient pending reads on disable.
  extern virtual function void set_enabled(bit en);

  // Function: set_mode
  //
  // Configures read-data checking latency (`STD_FIFO_FWFT` or `STD_FIFO_REGISTERED`).
  extern virtual function void set_mode(std_fifo_mode_e mode);

  // Function: get_mode
  //
  // Returns the active <std_fifo_mode_e> configured on this monitor.
  extern virtual function std_fifo_mode_e get_mode();

  // Function: set_allow_full_push_pop
  //
  // Configures whether simultaneous `push && pop` while full is legal.
  extern virtual function void set_allow_full_push_pop(bit en);

  // Function: set_allow_empty_bypass
  //
  // Configures whether cut-through `push && pop` while empty is legal.
  extern virtual function void set_allow_empty_bypass(bit en);

  // Function: set_check_count
  //
  // Enables or disables checking `vif.count` against golden occupancy.
  extern virtual function void set_check_count(bit en);

  // Function: set_watermarks
  //
  // Enables or disables checking `vif.almost_full` / `vif.almost_empty` and
  // sets golden thresholds ~afull_th~ and ~aempty_th~.
  extern virtual function void set_watermarks(
    bit          en,
    int unsigned afull_th,
    int unsigned aempty_th
  );

  // Function: set_check_eot_empty
  //
  // Enables or disables the `check_phase` `STD_FIFO_EOT_LEAK` check.
  extern virtual function void set_check_eot_empty(bit en);

  // Function: set_ref_model
  //
  // Replaces the golden <std_fifo_ref #(T, DEPTH)> instance with ~ref_m~.
  extern virtual function void set_ref_model(ref_t ref_m);

  // Function: get_ref_model
  //
  // Returns the active <std_fifo_ref #(T, DEPTH)> golden model handle.
  extern virtual function ref_t get_ref_model();

  // Function: get_stats
  //
  // Returns cumulative <std_fifo_stat_t> telemetry recorded by this monitor.
  extern virtual function std_fifo_stat_t get_stats();

  // Function: get_error_count
  //
  // Returns cumulative protocol and data error count reported by this monitor.
  extern virtual function int unsigned get_error_count();

  // Function: get_reset_count
  //
  // Returns the number of active-low reset episodes observed on `vif.rst_n`.
  extern virtual function int unsigned get_reset_count();

  extern protected virtual function void m_handle_reset();
  extern protected virtual function void m_check_flags();
  extern protected virtual function void m_complete_pop(
    value_t          act_data,
    value_t          exp_data,
    longint unsigned push_cyc,
    longint unsigned pop_cyc,
    int unsigned     residency,
    bit              bypass
  );
  extern protected virtual function void m_update_stats(
    step_res_t res
  );
  extern protected virtual function void m_sample_active();
  extern protected virtual function void m_report_err(string id, string msg);

endclass : std_fifo_monitor

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes golden reference model and zeroes telemetry records.
function std_fifo_monitor::new(
  string        name   = "std_fifo_monitor",
  uvm_component parent = null
);
  value_t zero_v;
  super.new(name, parent);
  m_ref          = ref_t::type_id::create("m_ref");
  m_pend_rd_data = zero_v;
  m_stats        = '{
    pushes:                 64'd0,
    pops:                   64'd0,
    peak_occupancy:         32'd0,
    full_cycles:            64'd0,
    empty_cycles:           64'd0,
    sim_push_pop_full_hits: 64'd0,
    empty_bypass_hits:      64'd0,
    wrap_hits:              64'd0
  };
endfunction : new

// Constructs analysis port and fetches optional vif from uvm_config_db.
function void std_fifo_monitor::build_phase(uvm_phase phase);
  vif_t cfg_vif;
  super.build_phase(phase);
  ap = new("ap", this);
  if (vif == null) begin
    if (uvm_config_db#(vif_t)::get(this, "", "vif", cfg_vif)) begin
      vif = cfg_vif;
    end
  end
endfunction : build_phase

// Binds virtual interface handle.
function void std_fifo_monitor::set_vif(vif_t v);
  vif = v;
endfunction : set_vif

// Enables or disables monitor sampling and clears transient pending state.
function void std_fifo_monitor::set_enabled(bit en);
  m_enabled = en;
  if (!en) begin
    m_pend_rd_valid = 1'b0;
  end
endfunction : set_enabled

// Configures FWFT or registered read-data checking mode.
function void std_fifo_monitor::set_mode(std_fifo_mode_e mode);
  m_mode          = mode;
  m_pend_rd_valid = 1'b0;
endfunction : set_mode

// Returns active read-data checking mode.
function std_fifo_mode_e std_fifo_monitor::get_mode();
  return m_mode;
endfunction : get_mode

// Configures simultaneous push+pop legality while full on golden model.
function void std_fifo_monitor::set_allow_full_push_pop(bit en);
  if (m_ref != null) begin
    m_ref.set_allow_full_push_pop(en);
  end
endfunction : set_allow_full_push_pop

// Configures cut-through push+pop bypass while empty on golden model.
function void std_fifo_monitor::set_allow_empty_bypass(bit en);
  if (m_ref != null) begin
    m_ref.set_allow_empty_bypass(en);
  end
endfunction : set_allow_empty_bypass

// Configures vif.count checking enable.
function void std_fifo_monitor::set_check_count(bit en);
  m_check_count = en;
endfunction : set_check_count

// Configures watermark checking enable and updates golden watermark thresholds.
function void std_fifo_monitor::set_watermarks(
  bit          en,
  int unsigned afull_th,
  int unsigned aempty_th
);
  m_check_watermarks = en;
  if (m_ref != null) begin
    m_ref.set_watermarks(afull_th, aempty_th);
  end
endfunction : set_watermarks

// Configures end-of-test empty drain checking enable.
function void std_fifo_monitor::set_check_eot_empty(bit en);
  m_check_eot_empty = en;
endfunction : set_check_eot_empty

// Replaces internal golden reference model handle when non-null.
function void std_fifo_monitor::set_ref_model(ref_t ref_m);
  if (ref_m != null) begin
    m_ref = ref_m;
  end
endfunction : set_ref_model

// Returns active golden reference model handle.
function std_fifo_monitor::ref_t std_fifo_monitor::get_ref_model();
  return m_ref;
endfunction : get_ref_model

// Returns cumulative monitor telemetry structure.
function std_fifo_stat_t std_fifo_monitor::get_stats();
  return m_stats;
endfunction : get_stats

// Returns cumulative protocol/data error count.
function int unsigned std_fifo_monitor::get_error_count();
  return m_error_count;
endfunction : get_error_count

// Returns observed active-low reset episode count.
function int unsigned std_fifo_monitor::get_reset_count();
  return m_reset_count;
endfunction : get_reset_count

// Increments error counter and emits UVM_ERROR with id.
function void std_fifo_monitor::m_report_err(string id, string msg);
  m_error_count++;
  uvm_report_error(id, msg, UVM_NONE, `__FILE__, `__LINE__);
endfunction : m_report_err

// Clears pending registered reads and resets golden FIFO during active-low reset.
function void std_fifo_monitor::m_handle_reset();
  if (!m_in_rst_seen) begin
    m_reset_count++;
    m_in_rst_seen = 1'b1;
  end
  m_pend_rd_valid = 1'b0;
  if (m_ref != null) begin
    m_ref.reset();
  end
endfunction : m_handle_reset

// Compares vif full, empty, optional count, and optional watermarks against m_ref.
function void std_fifo_monitor::m_check_flags();
  int unsigned      exp_occ;
  logic [CNT_W-1:0] exp_cnt;
  bit               exp_full;
  bit               exp_empty;
  bit               exp_afull;
  bit               exp_aempty;
  bit               mismatch;

  exp_occ    = m_ref.get_occupancy();
  exp_cnt    = CNT_W'(exp_occ);
  exp_full   = m_ref.is_full();
  exp_empty  = m_ref.is_empty();
  exp_afull  = m_ref.is_almost_full();
  exp_aempty = m_ref.is_almost_empty();

  mismatch = (vif.full !== exp_full) || (vif.empty !== exp_empty);
  if (m_check_count && (vif.count !== exp_cnt)) begin
    mismatch = 1'b1;
  end
  if (m_check_watermarks &&
      ((vif.almost_full !== exp_afull) || (vif.almost_empty !== exp_aempty))) begin
    mismatch = 1'b1;
  end

  if (mismatch) begin
    string fmt;
    fmt = {
      "[%s] Flag mismatch at cycle %0d: full=%0b(exp %0b) empty=%0b(exp %0b) ",
      "count=%0d(exp %0d,chk=%0b) afull=%0b(exp %0b,chk=%0b) ",
      "aempty=%0b(exp %0b,chk=%0b)"
    };
    m_report_err("STD_FIFO_FLAG_MISMATCH",
      $sformatf(fmt, get_full_name(), m_cycle,
        vif.full, exp_full, vif.empty, exp_empty,
        vif.count, exp_cnt, m_check_count,
        vif.almost_full, exp_afull, m_check_watermarks,
        vif.almost_empty, exp_aempty, m_check_watermarks));
  end
endfunction : m_check_flags

// Verifies popped payload equality and broadcasts a populated std_fifo_item on ap.
function void std_fifo_monitor::m_complete_pop(
  value_t          act_data,
  value_t          exp_data,
  longint unsigned push_cyc,
  longint unsigned pop_cyc,
  int unsigned     residency,
  bit              bypass
);
  item_t item;
  if (act_data !== exp_data) begin
    m_report_err("STD_FIFO_DATA_MISMATCH",
      $sformatf("[%s] Pop data mismatch at cycle %0d (mode=%s): act='h%0h exp='h%0h",
        get_full_name(), m_cycle, m_mode.name(), act_data, exp_data));
  end
  item                  = item_t::type_id::create("item");
  item.data             = act_data;
  item.push_cycle       = push_cyc;
  item.pop_cycle        = pop_cyc;
  item.residency_cycles = residency;
  item.was_bypass       = bypass;
  ap.write(item);
endfunction : m_complete_pop

// Updates cumulative telemetry counters after a step result.
function void std_fifo_monitor::m_update_stats(
  step_res_t res
);
  int unsigned post_occ;
  if (res.push_accepted) begin
    m_stats.pushes++;
  end
  if (res.pop_accepted) begin
    m_stats.pops++;
  end
  if (res.sim_full_push_pop) begin
    m_stats.sim_push_pop_full_hits++;
  end
  if (res.was_bypass) begin
    m_stats.empty_bypass_hits++;
  end
  m_stats.wrap_hits += std_fifo_u64_t'(res.wrap_delta);

  post_occ = m_ref.get_occupancy();
  if (post_occ > m_stats.peak_occupancy) begin
    m_stats.peak_occupancy = post_occ;
  end
endfunction : m_update_stats

// Evaluates pending registered reads, flag checks, push/pop transitions, and stats.
function void std_fifo_monitor::m_sample_active();
  step_res_t res;

  m_in_rst_seen = 1'b0;

  if (m_pend_rd_valid) begin
    m_pend_rd_valid = 1'b0;
    m_complete_pop(
      vif.pop_data,
      m_pend_rd_data,
      m_pend_push_cycle,
      m_pend_pop_cycle,
      m_pend_residency,
      m_pend_was_bypass
    );
  end

  if (m_ref.is_full()) begin
    m_stats.full_cycles++;
  end
  if (m_ref.is_empty()) begin
    m_stats.empty_cycles++;
  end

  m_check_flags();

  m_ref.step(
    (vif.push === 1'b1),
    vif.push_data,
    (vif.pop === 1'b1),
    m_cycle,
    res
  );

  if (res.overflow) begin
    m_report_err("STD_FIFO_OVERFLOW",
      $sformatf("[%s] Push while full without legal simultaneous pop at cycle %0d (occ=%0d)",
        get_full_name(), m_cycle, DEPTH));
  end

  if (res.underflow) begin
    m_report_err("STD_FIFO_UNDERFLOW",
      $sformatf("[%s] Pop while empty without legal cut-through bypass at cycle %0d",
        get_full_name(), m_cycle));
  end

  m_update_stats(res);

  if (res.pop_accepted) begin
    if (m_mode == STD_FIFO_FWFT) begin
      m_complete_pop(
        vif.pop_data,
        res.exp_pop_data,
        res.exp_push_cycle,
        m_cycle,
        res.exp_residency,
        res.was_bypass
      );
    end else begin
      m_pend_rd_valid   = 1'b1;
      m_pend_rd_data    = res.exp_pop_data;
      m_pend_push_cycle = res.exp_push_cycle;
      m_pend_pop_cycle  = m_cycle;
      m_pend_residency  = res.exp_residency;
      m_pend_was_bypass = res.was_bypass;
    end
  end
endfunction : m_sample_active

// Passively samples vif on every rising clock edge.
task std_fifo_monitor::run_phase(uvm_phase phase);
  super.run_phase(phase);
  if (vif == null) begin
    uvm_report_fatal("STD_FIFO_VIF",
      $sformatf("[%s] Null std_fifo_if virtual interface handle", get_full_name()),
      UVM_NONE, `__FILE__, `__LINE__);
    return;
  end
  forever begin
    @(posedge vif.clk);
    m_cycle++;
    if (!m_enabled) begin
      continue;
    end
    if (vif.rst_n === 1'b0) begin
      m_handle_reset();
    end else if (vif.rst_n === 1'b1) begin
      m_sample_active();
    end
  end
endtask : run_phase

// Checks that the golden FIFO drained completely by end of test when enabled.
function void std_fifo_monitor::check_phase(uvm_phase phase);
  super.check_phase(phase);
  if (m_enabled && m_check_eot_empty && (m_ref != null) &&
      (m_ref.get_occupancy() > 32'd0)) begin
    m_report_err("STD_FIFO_EOT_LEAK",
      $sformatf("[%s] End-of-test FIFO leak: %0d un-drained item(s) remain",
        get_full_name(), m_ref.get_occupancy()));
  end
endfunction : check_phase

// Emits cumulative FIFO occupancy, corner-case, and error telemetry under STD_FIFO.
function void std_fifo_monitor::report_phase(uvm_phase phase);
  string fmt;
  super.report_phase(phase);
  if (uvm_report_enabled(UVM_LOW, UVM_INFO, "STD_FIFO") == 0) begin
    return;
  end
  fmt = {
    "[%s] FIFO Summary (mode=%s depth=%0d pushes=%0d pops=%0d ",
    "peak_occ=%0d/%0d full_cyc=%0d empty_cyc=%0d full_pp=%0d ",
    "bypass=%0d wraps=%0d resets=%0d errors=%0d)"
  };
  uvm_report_info("STD_FIFO",
    $sformatf(fmt, get_full_name(), m_mode.name(), DEPTH,
      m_stats.pushes, m_stats.pops, m_stats.peak_occupancy, DEPTH,
      m_stats.full_cycles, m_stats.empty_cycles,
      m_stats.sim_push_pop_full_hits, m_stats.empty_bypass_hits,
      m_stats.wrap_hits, m_reset_count, m_error_count),
    UVM_LOW, `__FILE__, `__LINE__);
endfunction : report_phase

`endif // STD_FIFO_MONITOR_SVH
