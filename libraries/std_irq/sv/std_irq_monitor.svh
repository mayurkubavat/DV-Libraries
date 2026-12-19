//------------------------------------------------------------------------------
//
// CLASS: std_irq_monitor
//
// Passive UVM monitor for `N`-vector synchronous interrupt controllers
// connected via <std_irq_if #(N)>. Compares observed `status`, `pending`, and
// `irq_out` every post-reset clock edge against its internal or attached
// <std_irq_ref #(N)>, isolates lost-interrupt W1C races (`STD_IRQ_RACE_LOST`),
// enforces ISR service-latency bounds (`STD_IRQ_SERVICE_TIMEOUT`), broadcasts
// lifecycle <std_irq_item #(N)> events on `ap`, and logs a per-vector summary
// table under `STD_IRQ` in `report_phase`.
//
// Example:
//| std_irq_monitor #(16) mon;
//| mon = std_irq_monitor #(16)::type_id::create("mon", this);
//| mon.set_vif(u_irq_if);
//| mon.set_max_service_cycles(64);
//| mon.get_ref_model().set_src_mode(12, STD_IRQ_LEVEL_RAW);
//
// CONTRACT
//   * [mon.x] Reports `STD_IRQ_CTRL_X` `UVM_ERROR` once per unknown episode out
//     of reset when X/Z appears on `hw_set`, `sw_w1c_en`, active `sw_w1c_data`,
//     `sw_w1s_en`, active `sw_w1s_data`, `irq_mask`, `status`, `pending`, or
//     `irq_out` (or when <set_x_inject> is enabled).
//   * [mon.race_lost] Reports `STD_IRQ_RACE_LOST` `UVM_ERROR` when
//     `vif.status[i]` mismatches expected `1'b1` on the cycle immediately
//     following a same-cycle `hw_set[i] && sw_w1c_en && sw_w1c_data[i]`
//     collision on a sticky vector.
//   * [mon.status] Reports `STD_IRQ_STATUS_MISMATCH` `UVM_ERROR` on any
//     non-race `vif.status !== exp_status` mismatch.
//   * [mon.pending] Reports `STD_IRQ_PENDING_MISMATCH` `UVM_ERROR` when
//     `vif.pending !== exp_pending`.
//   * [mon.out] Reports `STD_IRQ_OUT_MISMATCH` `UVM_ERROR` when
//     `vif.irq_out !== exp_irq_out`.
//   * [mon.timeout] When `max_service_cycles > 0`, reports
//     `STD_IRQ_SERVICE_TIMEOUT` `UVM_ERROR` once per episode if `vif.pending[i]`
//     remains unserviced for `> max_service_cycles` consecutive cycles.
//   * [mon.ap] Publishes <std_irq_item #(N)> transactions on `ap` for rising
//     pending assertions (`STD_IRQ_EV_ASSERT`), W1C clears with measured
//     `service_cycles` (`STD_IRQ_EV_CLEAR`), and same-cycle `hw_set` + `sw_w1c`
//     collisions (`STD_IRQ_EV_RACE`), and logs per-vector statistics in
//     `report_phase` under `"STD_IRQ"`.
//
//------------------------------------------------------------------------------

`ifndef STD_IRQ_MONITOR_SVH
`define STD_IRQ_MONITOR_SVH

//------------------------------------------------------------------------------
// Class: std_irq_monitor
//
// Passive UVM interrupt controller protocol monitor, race checker, and logger.
//------------------------------------------------------------------------------
class std_irq_monitor #(int unsigned N = 32'd16) extends uvm_monitor;

  `uvm_component_param_utils(std_irq_monitor #(N))

  typedef virtual std_irq_if #(N) vif_t;
  typedef logic [N-1:0]           vec_t;

  vif_t                                  vif;
  uvm_analysis_port #(std_irq_item #(N)) ap;

  protected std_irq_ref #(N)   m_ref;
  protected bit                m_enabled            = 1'b1;
  protected int unsigned       m_max_service_cycles = 32'd0;
  protected bit                m_inj_x              = 1'b0;
  protected bit                m_x_fired            = 1'b0;
  protected bit                m_in_rst_seen        = 1'b0;

  protected vec_t              m_prev_race_vec      = '0;
  protected vec_t              m_prev_obs_pending   = '0;
  protected longint unsigned   m_cycle              = 64'd0;
  protected longint unsigned   m_total_asserts      = 64'd0;
  protected longint unsigned   m_total_clears       = 64'd0;
  protected longint unsigned   m_total_races        = 64'd0;
  protected int unsigned       m_reset_count        = 32'd0;
  protected int unsigned       m_error_count        = 32'd0;
  protected std_irq_vec_stat_t m_stats[0:N-1];

  // Function: new
  //
  // Creates an interrupt monitor named ~name~ under ~parent~ with an internal
  // default <std_irq_ref #(N)> predictor.
  extern function new(string name = "std_irq_monitor", uvm_component parent = null);

  // Function: build_phase
  //
  // Constructs `ap` and resolves optional `vif` and `max_service_cycles` from
  // `uvm_config_db`.
  extern virtual function void build_phase(uvm_phase phase);

  // Task: run_phase
  //
  // Passively samples `vif` on every `@(posedge vif.clk)` and runs IRQ checks.
  extern virtual task run_phase(uvm_phase phase);

  // Function: report_phase
  //
  // Logs a per-vector trigger, clear, race, and max-service-latency table under
  // `"STD_IRQ"`.
  extern virtual function void report_phase(uvm_phase phase);

  // Function: set_vif
  //
  // Binds virtual interface handle ~v~ directly to this monitor.
  extern virtual function void set_vif(vif_t v);

  // Function: set_enabled
  //
  // Enables or disables sampling and clears transient tracking when disabled.
  extern virtual function void set_enabled(bit en);

  // Function: set_ref_model
  //
  // Attaches external reference predictor ~ref_m~ (`null` disables ref checks).
  extern virtual function void set_ref_model(std_irq_ref #(N) ref_m);

  // Function: get_ref_model
  //
  // Returns the active internal or attached <std_irq_ref #(N)> handle.
  extern virtual function std_irq_ref #(N) get_ref_model();

  // Function: set_max_service_cycles
  //
  // Configures the per-vector pending service-latency timeout (`0` disables).
  extern virtual function void set_max_service_cycles(int unsigned max_cycles);

  // Function: set_x_inject
  //
  // Enables or disables synthetic unknown injection for two-state simulators.
  extern virtual function void set_x_inject(bit x_en);

  // Function: get_vec_stat
  //
  // Returns the accumulated <std_irq_vec_stat_t> telemetry record for ~idx~.
  extern virtual function std_irq_vec_stat_t get_vec_stat(int unsigned idx);

  // Function: get_total_races
  //
  // Returns cumulative same-cycle `hw_set` + `sw_w1c` race collisions observed.
  extern virtual function longint unsigned get_total_races();

  // Function: get_error_count
  //
  // Returns cumulative protocol and predictor errors reported by this monitor.
  extern virtual function int unsigned get_error_count();

  // Function: get_reset_count
  //
  // Returns the number of active-low reset episodes observed on `vif.rst_n`.
  extern virtual function int unsigned get_reset_count();

  extern protected virtual function void m_clear_transient();
  extern protected virtual function void m_handle_reset();
  extern protected virtual function bit  m_check_ctrl_x(
    vec_t hw_s,
    logic w1c_en,
    vec_t w1c_d,
    logic w1s_en,
    vec_t w1s_d
  );
  extern protected virtual function void m_check_status_ref(
    vec_t obs_status,
    vec_t exp_status
  );
  extern protected virtual function void m_check_ref(
    vec_t obs_status,
    vec_t obs_pending,
    logic obs_irq_out,
    vec_t obs_mask,
    vec_t exp_status,
    vec_t exp_pending,
    logic exp_irq_out
  );
  extern protected virtual function void m_track_pending_service(
    int unsigned idx,
    bit          pend_i,
    int unsigned svc
  );
  extern protected virtual function bit  m_update_vec(
    int unsigned idx,
    bit          hw_i,
    bit          w1c_i,
    bit          pend_i,
    vec_t        obs_status,
    vec_t        obs_pending,
    logic        obs_irq_out
  );
  extern protected virtual function void m_publish_event(
    std_irq_event_e kind,
    int unsigned    vec_idx,
    vec_t           obs_status,
    vec_t           obs_pending,
    logic           obs_irq_out,
    int unsigned    svc_cycles
  );
  extern protected virtual function void m_sample_active();
  extern protected virtual function void m_report_err(string id, string msg);

endclass : std_irq_monitor

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes internal reference predictor and per-vector telemetry records.
function std_irq_monitor::new(
  string        name   = "std_irq_monitor",
  uvm_component parent = null
);
  super.new(name, parent);
  m_ref = std_irq_ref#(N)::type_id::create("m_ref");
  for (int unsigned i = 32'd0; i < N; i++) begin
    m_stats[i] = '{hw_sets: 64'd0, sw_clears: 64'd0, same_cycle_races: 64'd0,
                   cur_pending_cycles: 32'd0, max_service_cycles: 32'd0,
                   timeout_reported: 1'b0};
  end
endfunction : new

// Constructs analysis port and resolves optional vif and timeout config knobs.
function void std_irq_monitor::build_phase(uvm_phase phase);
  vif_t        cfg_vif;
  int unsigned cfg_timeout;
  super.build_phase(phase);
  ap = new("ap", this);
  if (vif == null) begin
    if (uvm_config_db#(vif_t)::get(this, "", "vif", cfg_vif)) begin
      vif = cfg_vif;
    end
  end
  if (uvm_config_db#(int unsigned)::get(this, "", "max_service_cycles", cfg_timeout)) begin
    m_max_service_cycles = cfg_timeout;
  end
endfunction : build_phase

// Binds virtual interface handle.
function void std_irq_monitor::set_vif(vif_t v);
  vif = v;
endfunction : set_vif

// Enables or disables monitor sampling and clears transient counters when off.
function void std_irq_monitor::set_enabled(bit en);
  m_enabled = en;
  if (!en) begin
    m_clear_transient();
  end
endfunction : set_enabled

// Attaches external reference predictor handle (null disables reference checks).
function void std_irq_monitor::set_ref_model(std_irq_ref #(N) ref_m);
  m_ref = ref_m;
endfunction : set_ref_model

// Returns active reference predictor handle.
function std_irq_ref #(N) std_irq_monitor::get_ref_model();
  return m_ref;
endfunction : get_ref_model

// Sets maximum allowed consecutive pending cycles before timeout error.
function void std_irq_monitor::set_max_service_cycles(int unsigned max_cycles);
  m_max_service_cycles = max_cycles;
endfunction : set_max_service_cycles

// Enables or disables synthetic X fault injection.
function void std_irq_monitor::set_x_inject(bit x_en);
  m_inj_x = x_en;
endfunction : set_x_inject

// Returns telemetry struct for vector idx.
function std_irq_vec_stat_t std_irq_monitor::get_vec_stat(int unsigned idx);
  std_irq_vec_stat_t zero_s;
  zero_s = '{hw_sets: 64'd0, sw_clears: 64'd0, same_cycle_races: 64'd0,
             cur_pending_cycles: 32'd0, max_service_cycles: 32'd0,
             timeout_reported: 1'b0};
  if (idx >= N) begin
    return zero_s;
  end
  return m_stats[idx];
endfunction : get_vec_stat

// Returns cumulative same-cycle hw_set + sw_w1c race count.
function longint unsigned std_irq_monitor::get_total_races();
  return m_total_races;
endfunction : get_total_races

// Returns cumulative error count emitted by this monitor.
function int unsigned std_irq_monitor::get_error_count();
  return m_error_count;
endfunction : get_error_count

// Returns observed active-low reset episode count.
function int unsigned std_irq_monitor::get_reset_count();
  return m_reset_count;
endfunction : get_reset_count

// Increments error counter and emits UVM_ERROR with id.
function void std_irq_monitor::m_report_err(string id, string msg);
  m_error_count++;
  uvm_report_error(id, msg, UVM_NONE, `__FILE__, `__LINE__);
endfunction : m_report_err

// Clears transient per-episode flags without erasing cumulative statistics.
function void std_irq_monitor::m_clear_transient();
  m_x_fired          = 1'b0;
  m_prev_race_vec    = '0;
  m_prev_obs_pending = '0;
  for (int unsigned i = 32'd0; i < N; i++) begin
    m_stats[i].cur_pending_cycles = 32'd0;
    m_stats[i].timeout_reported   = 1'b0;
  end
endfunction : m_clear_transient

// Resets transient state and reference predictor while rst_n is asserted low.
function void std_irq_monitor::m_handle_reset();
  if (!m_in_rst_seen) begin
    m_reset_count++;
    m_in_rst_seen = 1'b1;
  end
  m_clear_transient();
  if (m_ref != null) begin
    m_ref.reset();
  end
endfunction : m_handle_reset

// Checks interface control and status signals for X/Z out of reset.
function bit std_irq_monitor::m_check_ctrl_x(
  vec_t hw_s,
  logic w1c_en,
  vec_t w1c_d,
  logic w1s_en,
  vec_t w1s_d
);
  bit has_x;
  has_x = m_inj_x ||
          $isunknown(hw_s) ||
          $isunknown(w1c_en) ||
          ((w1c_en === 1'b1) && $isunknown(w1c_d)) ||
          $isunknown(w1s_en) ||
          ((w1s_en === 1'b1) && $isunknown(w1s_d)) ||
          $isunknown(vif.irq_mask) ||
          $isunknown(vif.status) ||
          $isunknown(vif.pending) ||
          $isunknown(vif.irq_out);

  if (has_x) begin
    if (!m_x_fired) begin
      m_x_fired = 1'b1;
      m_report_err("STD_IRQ_CTRL_X",
        $sformatf("[%s] Unknown (X/Z) on IRQ interface at cycle %0d (inj_x=%0b)",
          get_full_name(), m_cycle, m_inj_x));
    end
  end else begin
    m_x_fired = 1'b0;
  end
  return has_x;
endfunction : m_check_ctrl_x

// Splits status mismatches into STD_IRQ_RACE_LOST vs STD_IRQ_STATUS_MISMATCH.
function void std_irq_monitor::m_check_status_ref(
  vec_t obs_status,
  vec_t exp_status
);
  vec_t        race_lost_mask;
  vec_t        other_err_mask;
  int unsigned first_race_idx;
  race_lost_mask = '0;
  other_err_mask = '0;
  first_race_idx = 32'd0;

  for (int unsigned i = 32'd0; i < N; i++) begin
    if (obs_status[i] !== exp_status[i]) begin
      if ((exp_status[i] === 1'b1) && m_prev_race_vec[i]) begin
        if (race_lost_mask == '0) begin
          first_race_idx = i;
        end
        race_lost_mask[i] = 1'b1;
      end else begin
        other_err_mask[i] = 1'b1;
      end
    end
  end

  if (race_lost_mask != '0) begin
    m_report_err("STD_IRQ_RACE_LOST",
      $sformatf(
        "[%s] Lost IRQ after hw_set+sw_w1c race (vec=%0d mask='h%0h act='h%0h exp='h%0h) at cycle %0d",
        get_full_name(), first_race_idx, race_lost_mask,
        obs_status, exp_status, m_cycle));
  end
  if (other_err_mask != '0) begin
    m_report_err("STD_IRQ_STATUS_MISMATCH",
      $sformatf("[%s] Status mismatch at cycle %0d: act_status='h%0h exp_status='h%0h",
        get_full_name(), m_cycle, obs_status, exp_status));
  end
endfunction : m_check_status_ref

// Compares observed status, pending, and irq_out against predictor outputs.
function void std_irq_monitor::m_check_ref(
  vec_t obs_status,
  vec_t obs_pending,
  logic obs_irq_out,
  vec_t obs_mask,
  vec_t exp_status,
  vec_t exp_pending,
  logic exp_irq_out
);
  if (obs_status !== exp_status) begin
    m_check_status_ref(obs_status, exp_status);
  end

  if (obs_pending !== exp_pending) begin
    m_report_err("STD_IRQ_PENDING_MISMATCH",
      $sformatf("[%s] Pending mismatch at cycle %0d: mask='h%0h act='h%0h exp='h%0h",
        get_full_name(), m_cycle, obs_mask, obs_pending, exp_pending));
  end

  if (obs_irq_out !== exp_irq_out) begin
    m_report_err("STD_IRQ_OUT_MISMATCH",
      $sformatf("[%s] Output mismatch at cycle %0d: pending='h%0h act=%0b exp=%0b",
        get_full_name(), m_cycle, obs_pending, obs_irq_out, exp_irq_out));
  end
endfunction : m_check_ref

// Constructs and broadcasts a std_irq_item event on ap.
function void std_irq_monitor::m_publish_event(
  std_irq_event_e kind,
  int unsigned    vec_idx,
  vec_t           obs_status,
  vec_t           obs_pending,
  logic           obs_irq_out,
  int unsigned    svc_cycles
);
  std_irq_item #(N) item;
  item = std_irq_item#(N)::type_id::create("item");
  item.init_event(kind, vec_idx, obs_status, obs_pending, obs_irq_out,
                  svc_cycles, m_cycle);
  ap.write(item);
endfunction : m_publish_event

// Tracks consecutive pending duration and service-latency timeout for idx.
function void std_irq_monitor::m_track_pending_service(
  int unsigned idx,
  bit          pend_i,
  int unsigned svc
);
  if (!pend_i) begin
    m_stats[idx].cur_pending_cycles = 32'd0;
    m_stats[idx].timeout_reported   = 1'b0;
    return;
  end
  m_stats[idx].cur_pending_cycles = svc;
  if (svc > m_stats[idx].max_service_cycles) begin
    m_stats[idx].max_service_cycles = svc;
  end
  if ((m_max_service_cycles > 32'd0) && !m_stats[idx].timeout_reported &&
      (svc > m_max_service_cycles)) begin
    m_stats[idx].timeout_reported = 1'b1;
    m_report_err("STD_IRQ_SERVICE_TIMEOUT",
      $sformatf(
        "[%s] Vector %0d pending unserviced for %0d cycles (> max=%0d) at cycle %0d",
        get_full_name(), idx, svc, m_max_service_cycles, m_cycle));
  end
endfunction : m_track_pending_service

// Updates counters, service latency, and ap items for single vector idx.
function bit std_irq_monitor::m_update_vec(
  int unsigned idx,
  bit          hw_i,
  bit          w1c_i,
  bit          pend_i,
  vec_t        obs_status,
  vec_t        obs_pending,
  logic        obs_irq_out
);
  bit          is_sticky;
  bit          raced;
  int unsigned svc;

  is_sticky = (m_ref == null) ||
              (m_ref.get_src_mode(idx) == STD_IRQ_STICKY_W1C);
  raced     = is_sticky && hw_i && w1c_i;
  svc       = pend_i ? (m_stats[idx].cur_pending_cycles + 32'd1)
                     : m_stats[idx].cur_pending_cycles;

  if (hw_i) begin
    m_stats[idx].hw_sets++;
  end
  if (pend_i && (m_prev_obs_pending[idx] !== 1'b1)) begin
    m_total_asserts++;
    m_publish_event(STD_IRQ_EV_ASSERT, idx, obs_status, obs_pending, obs_irq_out, 32'd0);
  end
  if (raced) begin
    m_stats[idx].same_cycle_races++;
    m_total_races++;
    m_publish_event(STD_IRQ_EV_RACE, idx, obs_status, obs_pending, obs_irq_out, svc);
  end

  if (is_sticky && w1c_i) begin
    m_stats[idx].sw_clears++;
    m_total_clears++;
    if (svc > m_stats[idx].max_service_cycles) begin
      m_stats[idx].max_service_cycles = svc;
    end
    m_publish_event(STD_IRQ_EV_CLEAR, idx, obs_status, obs_pending, obs_irq_out, svc);
    m_stats[idx].cur_pending_cycles = 32'd0;
    m_stats[idx].timeout_reported   = 1'b0;
  end else begin
    m_track_pending_service(idx, pend_i, svc);
  end

  m_prev_obs_pending[idx] = pend_i;
  return raced;
endfunction : m_update_vec

// Evaluates X checks, reference predictor comparison, and vector telemetry.
function void std_irq_monitor::m_sample_active();
  vec_t hw_s;
  logic w1c_en;
  vec_t w1c_d;
  logic w1s_en;
  vec_t w1s_d;
  vec_t obs_mask;
  vec_t obs_status;
  vec_t obs_pending;
  logic obs_irq_out;
  vec_t w1c_vec;
  vec_t w1s_vec;
  vec_t exp_status;
  vec_t exp_pending;
  logic exp_irq_out;
  bit   has_x;

  hw_s        = vif.hw_set;
  w1c_en      = vif.sw_w1c_en;
  w1c_d       = vif.sw_w1c_data;
  w1s_en      = vif.sw_w1s_en;
  w1s_d       = vif.sw_w1s_data;
  obs_mask    = vif.irq_mask;
  obs_status  = vif.status;
  obs_pending = vif.pending;
  obs_irq_out = vif.irq_out;

  m_in_rst_seen = 1'b0;
  has_x         = m_check_ctrl_x(hw_s, w1c_en, w1c_d, w1s_en, w1s_d);
  w1c_vec       = (w1c_en === 1'b1) ? w1c_d : '0;
  w1s_vec       = (w1s_en === 1'b1) ? w1s_d : '0;

  if (m_ref != null) begin
    m_ref.step(hw_s, w1c_vec, w1s_vec, obs_mask,
               exp_status, exp_pending, exp_irq_out);
    if (!has_x) begin
      m_check_ref(obs_status, obs_pending, obs_irq_out, obs_mask,
                  exp_status, exp_pending, exp_irq_out);
    end
  end

  if (!has_x) begin
    vec_t next_race;
    next_race = '0;
    for (int unsigned i = 32'd0; i < N; i++) begin
      next_race[i] = m_update_vec(
        i, (hw_s[i] === 1'b1), (w1c_vec[i] === 1'b1),
        (obs_pending[i] === 1'b1), obs_status, obs_pending, obs_irq_out
      );
    end
    m_prev_race_vec = next_race;
  end
endfunction : m_sample_active

// Passively samples vif on every positive clock edge.
task std_irq_monitor::run_phase(uvm_phase phase);
  super.run_phase(phase);
  if (vif == null) begin
    uvm_report_fatal("STD_IRQ_VIF",
      $sformatf("[%s] Null std_irq_if virtual interface handle", get_full_name()),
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
    end else begin
      m_clear_transient();
    end
  end
endtask : run_phase

// Emits per-vector trigger, clear, same-cycle race, and peak service summary.
function void std_irq_monitor::report_phase(uvm_phase phase);
  super.report_phase(phase);
  if (uvm_report_enabled(UVM_LOW, UVM_INFO, "STD_IRQ") == 0) begin
    return;
  end
  uvm_report_info("STD_IRQ",
    $sformatf(
      "[%s] IRQ Summary (asserts=%0d clears=%0d same_cycle_races=%0d resets=%0d errors=%0d)",
      get_full_name(), m_total_asserts, m_total_clears, m_total_races,
      m_reset_count, m_error_count),
    UVM_LOW, `__FILE__, `__LINE__);
  for (int unsigned i = 32'd0; i < N; i++) begin
    uvm_report_info("STD_IRQ",
      $sformatf(
        "  VEC[%2d] | hw_sets=%6d | sw_clears=%6d | same_cycle_races=%5d | max_service_cycles=%5d",
        i, m_stats[i].hw_sets, m_stats[i].sw_clears,
        m_stats[i].same_cycle_races, m_stats[i].max_service_cycles),
      UVM_LOW, `__FILE__, `__LINE__);
  end
endfunction : report_phase

`endif // STD_IRQ_MONITOR_SVH
