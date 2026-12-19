//------------------------------------------------------------------------------
//
// CLASS: std_arb_monitor
//
// Passive UVM monitor for `N`-port synchronous arbiters connected via
// <std_arb_if #(N)>. Broadcasts accepted grants on `ap`, verifies arbiter
// safety and starvation properties every cycle, optionally checks exact grant
// vectors against <std_arb_ref #(N)>, and logs a per-port utilization and
// max-wait summary table in `report_phase`.
//
// Example:
//| std_arb_monitor #(4) mon;
//| mon = std_arb_monitor #(4)::type_id::create("mon", this);
//| mon.set_max_starve_grants(8);
//| mon.set_ref_model(ref_m);
//
// CONTRACT
//   * [mon.onehot] Reports `STD_ARB_MULTI_GNT` `UVM_ERROR` out of reset if
//     `!$onehot0(vif.gnt)`.
//   * [mon.unreq] Reports `STD_ARB_UNREQ_GNT` `UVM_ERROR` out of reset if
//     `((vif.gnt & ~vif.req) != '0)`.
//   * [mon.work] When work-conserving checking is enabled (default `1'b1`),
//     reports `STD_ARB_IDLE_GNT` `UVM_ERROR` if `(vif.req != '0) &&
//     (vif.ready === 1'b1) && (vif.gnt == '0)`.
//   * [mon.starve] Tracks `cur_wait_grants` per port across accepted grants to
//     other ports while `req[i]` stays continuously asserted, reporting
//     `STD_ARB_STARVE` `UVM_ERROR` when `cur_wait_grants > max_starve_grants`
//     (when `max_starve_grants > 0`).
//   * [mon.ref] When a <std_arb_ref #(N)> is attached via <set_ref_model>,
//     resets it on `rst_n === 1'b0` and reports `STD_ARB_POLICY_MISMATCH`
//     `UVM_ERROR` on any post-reset cycle where `vif.gnt !== exp_gnt`.
//   * [mon.ap] Broadcasts a <std_arb_item #(N)> on `ap` for every valid
//     accepted handshake (`$onehot(vif.gnt) && (vif.ready === 1'b1)`).
//
//------------------------------------------------------------------------------

`ifndef STD_ARB_MONITOR_SVH
`define STD_ARB_MONITOR_SVH

//------------------------------------------------------------------------------
// Class: std_arb_monitor
//
// Passive UVM arbiter protocol monitor, fairness checker, and telemetry logger.
//------------------------------------------------------------------------------
class std_arb_monitor #(int unsigned N = 32'd4) extends uvm_monitor;

  `uvm_component_param_utils(std_arb_monitor #(N))

  typedef virtual std_arb_if #(N) vif_t;

  vif_t                                 vif;
  uvm_analysis_port #(std_arb_item #(N)) ap;

  protected std_arb_ref #(N)    m_ref;
  protected bit                 m_enabled               = 1'b1;
  protected bit                 m_check_work_conserving = 1'b1;
  protected int unsigned        m_max_starve_grants     = 32'd64;
  protected bit                 m_in_rst_seen           = 1'b0;
  protected longint unsigned    m_cycle                 = 64'd0;
  protected longint unsigned    m_total_grants          = 64'd0;
  protected int unsigned        m_reset_count           = 32'd0;
  protected int unsigned        m_error_count           = 32'd0;
  protected std_arb_port_stat_t m_stats[0:N-1];

  // Function: new
  //
  // Creates an arbiter monitor component named ~name~ under ~parent~.
  extern function new(string name = "std_arb_monitor", uvm_component parent = null);

  // Function: build_phase
  //
  // Constructs `ap` and resolves `vif` from `uvm_config_db` when not preset.
  extern virtual function void build_phase(uvm_phase phase);

  // Task: run_phase
  //
  // Samples `vif` on every `@(posedge vif.clk)` and runs protocol checks.
  extern virtual task run_phase(uvm_phase phase);

  // Function: report_phase
  //
  // Logs a per-port grant share and max-wait summary table under `STD_ARB`.
  extern virtual function void report_phase(uvm_phase phase);

  // Function: set_vif
  //
  // Binds virtual interface handle ~v~ directly to this monitor.
  extern virtual function void set_vif(vif_t v);

  // Function: set_enabled
  //
  // Enables or disables cycle sampling and checking on this monitor.
  extern virtual function void set_enabled(bit en);

  // Function: set_work_conserving
  //
  // Enables or disables the `STD_ARB_IDLE_GNT` work-conservation check.
  extern virtual function void set_work_conserving(bit en);

  // Function: set_max_starve_grants
  //
  // Configures the per-requester bypassed-grant starvation bound (`0` disables).
  extern virtual function void set_max_starve_grants(int unsigned max_grants);

  // Function: set_ref_model
  //
  // Attaches optional cycle-accurate predictor ~ref_m~ (`null` detaches).
  extern virtual function void set_ref_model(std_arb_ref #(N) ref_m);

  // Function: get_total_grants
  //
  // Returns the cumulative count of accepted grants observed across simulation.
  extern virtual function longint unsigned get_total_grants();

  // Function: get_port_grants
  //
  // Returns the cumulative accepted grant count for port ~idx~.
  extern virtual function longint unsigned get_port_grants(int unsigned idx);

  // Function: get_port_max_wait
  //
  // Returns the peak consecutive bypassed grants observed for port ~idx~.
  extern virtual function int unsigned get_port_max_wait(int unsigned idx);

  // Function: get_error_count
  //
  // Returns the cumulative number of protocol errors reported by this monitor.
  extern virtual function int unsigned get_error_count();

  // Function: get_reset_count
  //
  // Returns the number of active-low reset episodes observed on `vif.rst_n`.
  extern virtual function int unsigned get_reset_count();

  extern protected virtual function void m_handle_reset();
  extern protected virtual function bit  m_check_safety();
  extern protected virtual function void m_sample_active();
  extern protected virtual function void m_update_fairness(
    bit          accepted,
    int unsigned u_winner
  );
  extern protected virtual function int  m_decode_winner(logic [N-1:0] gnt);
  extern protected virtual function void m_report_err(string id, string msg);

endclass : std_arb_monitor

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes per-port telemetry records.
function std_arb_monitor::new(
  string        name   = "std_arb_monitor",
  uvm_component parent = null
);
  super.new(name, parent);
  for (int unsigned i = 32'd0; i < N; i++) begin
    m_stats[i] = '{grants: 64'd0, cur_wait_grants: 32'd0,
                   max_wait_grants: 32'd0, starve_reported: 1'b0};
  end
endfunction : new

// Constructs analysis port and fetches optional vif / config knobs.
function void std_arb_monitor::build_phase(uvm_phase phase);
  vif_t        cfg_vif;
  int unsigned cfg_starve;
  super.build_phase(phase);
  ap = new("ap", this);
  if (vif == null) begin
    if (uvm_config_db#(vif_t)::get(this, "", "vif", cfg_vif)) begin
      vif = cfg_vif;
    end
  end
  if (uvm_config_db#(int unsigned)::get(this, "", "max_starve_grants", cfg_starve)) begin
    m_max_starve_grants = cfg_starve;
  end
endfunction : build_phase

// Binds virtual interface handle.
function void std_arb_monitor::set_vif(vif_t v);
  vif = v;
endfunction : set_vif

// Enables or disables monitor sampling and clears transient wait state on disable.
function void std_arb_monitor::set_enabled(bit en);
  m_enabled = en;
  if (!en) begin
    for (int unsigned i = 32'd0; i < N; i++) begin
      m_stats[i].cur_wait_grants = 32'd0;
      m_stats[i].starve_reported = 1'b0;
    end
  end
endfunction : set_enabled

// Configures work-conserving check enable.
function void std_arb_monitor::set_work_conserving(bit en);
  m_check_work_conserving = en;
endfunction : set_work_conserving

// Configures starvation threshold in bypassed accepted grants.
function void std_arb_monitor::set_max_starve_grants(int unsigned max_grants);
  m_max_starve_grants = max_grants;
endfunction : set_max_starve_grants

// Attaches or detaches exact reference predictor.
function void std_arb_monitor::set_ref_model(std_arb_ref #(N) ref_m);
  m_ref = ref_m;
endfunction : set_ref_model

// Returns cumulative accepted grants.
function longint unsigned std_arb_monitor::get_total_grants();
  return m_total_grants;
endfunction : get_total_grants

// Returns accepted grants for port idx.
function longint unsigned std_arb_monitor::get_port_grants(int unsigned idx);
  if (idx >= N) begin
    return 64'd0;
  end
  return m_stats[idx].grants;
endfunction : get_port_grants

// Returns peak wait grants for port idx.
function int unsigned std_arb_monitor::get_port_max_wait(int unsigned idx);
  if (idx >= N) begin
    return 32'd0;
  end
  return m_stats[idx].max_wait_grants;
endfunction : get_port_max_wait

// Returns cumulative protocol error count.
function int unsigned std_arb_monitor::get_error_count();
  return m_error_count;
endfunction : get_error_count

// Returns observed reset episode count.
function int unsigned std_arb_monitor::get_reset_count();
  return m_reset_count;
endfunction : get_reset_count

// Increments error counter and emits UVM_ERROR with id.
function void std_arb_monitor::m_report_err(string id, string msg);
  m_error_count++;
  uvm_report_error(id, msg, UVM_NONE, `__FILE__, `__LINE__);
endfunction : m_report_err

// Decodes one-hot grant bit index or returns -1.
function int std_arb_monitor::m_decode_winner(logic [N-1:0] gnt);
  for (int unsigned i = 32'd0; i < N; i++) begin
    if (gnt[i] === 1'b1) begin
      return int'(i);
    end
  end
  return -1;
endfunction : m_decode_winner

// Resets transient wait counters and reference predictor during active-low reset.
function void std_arb_monitor::m_handle_reset();
  if (!m_in_rst_seen) begin
    m_reset_count++;
    m_in_rst_seen = 1'b1;
  end
  for (int unsigned i = 32'd0; i < N; i++) begin
    m_stats[i].cur_wait_grants = 32'd0;
    m_stats[i].starve_reported = 1'b0;
  end
  if (m_ref != null) begin
    m_ref.reset();
  end
endfunction : m_handle_reset

// Updates per-requester grant counts and bypassed-grant starvation counters.
function void std_arb_monitor::m_update_fairness(
  bit          accepted,
  int unsigned u_winner
);
  if (accepted) begin
    m_total_grants++;
    m_stats[u_winner].grants++;
  end

  for (int unsigned i = 32'd0; i < N; i++) begin
    if (vif.req[i] !== 1'b1) begin
      m_stats[i].cur_wait_grants = 32'd0;
      m_stats[i].starve_reported = 1'b0;
    end else if (accepted) begin
      if (i == u_winner) begin
        m_stats[i].cur_wait_grants = 32'd0;
        m_stats[i].starve_reported = 1'b0;
      end else begin
        m_stats[i].cur_wait_grants++;
        if (m_stats[i].cur_wait_grants > m_stats[i].max_wait_grants) begin
          m_stats[i].max_wait_grants = m_stats[i].cur_wait_grants;
        end
        if ((m_max_starve_grants > 32'd0) &&
            !m_stats[i].starve_reported &&
            (m_stats[i].cur_wait_grants > m_max_starve_grants)) begin
          m_stats[i].starve_reported = 1'b1;
          m_report_err("STD_ARB_STARVE",
            $sformatf("[%s] Port %0d starved for %0d accepted grants (> max=%0d) at cycle %0d",
              get_full_name(), i, m_stats[i].cur_wait_grants,
              m_max_starve_grants, m_cycle));
        end
      end
    end
  end
endfunction : m_update_fairness

// Checks one-hot grant, unrequested grant, and optional work conservation.
function bit std_arb_monitor::m_check_safety();
  bit onehot_ok;
  onehot_ok = $onehot0(vif.gnt);
  if (!onehot_ok) begin
    m_report_err("STD_ARB_MULTI_GNT",
      $sformatf("[%s] Non-onehot0 grant gnt='b%0b (req='b%0b) at cycle %0d",
        get_full_name(), vif.gnt, vif.req, m_cycle));
  end

  if (!$isunknown(vif.gnt) && !$isunknown(vif.req) &&
      ((vif.gnt & ~vif.req) != '0)) begin
    m_report_err("STD_ARB_UNREQ_GNT",
      $sformatf("[%s] Grant to unrequested port gnt='b%0b req='b%0b at cycle %0d",
        get_full_name(), vif.gnt, vif.req, m_cycle));
  end

  if (m_check_work_conserving && !$isunknown(vif.req) &&
      (vif.req != '0) && (vif.ready === 1'b1) && (vif.gnt == '0)) begin
    m_report_err("STD_ARB_IDLE_GNT",
      $sformatf("[%s] Work-conserving violation: req='b%0b ready=1 gnt=0 at cycle %0d",
        get_full_name(), vif.req, m_cycle));
  end
  return onehot_ok;
endfunction : m_check_safety

// Evaluates safety checks, reference predictor, fairness, and ap broadcast.
function void std_arb_monitor::m_sample_active();
  logic [N-1:0] exp_gnt;
  bit           onehot_ok;
  bit           accepted;
  int           win_idx;
  int unsigned  u_win;

  m_in_rst_seen = 1'b0;
  onehot_ok     = m_check_safety();

  if (m_ref != null) begin
    m_ref.step(vif.req, vif.ready, exp_gnt);
    if (vif.gnt !== exp_gnt) begin
      m_report_err("STD_ARB_POLICY_MISMATCH",
        $sformatf("[%s] Policy mismatch at cycle %0d: req='b%0b ready=%0b act_gnt='b%0b exp_gnt='b%0b",
          get_full_name(), m_cycle, vif.req, vif.ready, vif.gnt, exp_gnt));
    end
  end

  win_idx  = (onehot_ok && (vif.gnt != '0)) ? m_decode_winner(vif.gnt) : -1;
  accepted = (win_idx >= 0) && (vif.ready === 1'b1);
  u_win    = (win_idx >= 0) ? std_arb_u32_t'(win_idx) : 32'd0;
  m_update_fairness(accepted, u_win);

  if (accepted) begin
    std_arb_item #(N) item;
    item            = std_arb_item#(N)::type_id::create("item");
    item.req        = vif.req;
    item.gnt        = vif.gnt;
    item.winner_idx = win_idx;
    item.cycle      = m_cycle;
    ap.write(item);
  end
endfunction : m_sample_active

// Passively samples vif on every positive clock edge.
task std_arb_monitor::run_phase(uvm_phase phase);
  super.run_phase(phase);
  if (vif == null) begin
    uvm_report_fatal("STD_ARB_VIF",
      $sformatf("[%s] Null std_arb_if virtual interface handle", get_full_name()),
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

// Emits per-port grant share and peak bypassed-grant wait summary table.
function void std_arb_monitor::report_phase(uvm_phase phase);
  super.report_phase(phase);
  if (uvm_report_enabled(UVM_LOW, UVM_INFO, "STD_ARB") == 0) begin
    return;
  end
  uvm_report_info("STD_ARB",
    $sformatf("[%s] Arbiter Summary (total_grants=%0d resets=%0d errors=%0d)",
      get_full_name(), m_total_grants, m_reset_count, m_error_count),
    UVM_LOW, `__FILE__, `__LINE__);
  for (int unsigned i = 32'd0; i < N; i++) begin
    longint unsigned share_x10;
    share_x10 = (m_total_grants > 64'd0)
              ? ((m_stats[i].grants * 64'd1000) / m_total_grants)
              : 64'd0;
    uvm_report_info("STD_ARB",
      $sformatf("  PORT[%0d] | grants=%8d | share=%3d.%01d%% | max_wait_grants=%5d",
        i, m_stats[i].grants, share_x10 / 64'd10, share_x10 % 64'd10,
        m_stats[i].max_wait_grants),
      UVM_LOW, `__FILE__, `__LINE__);
  end
endfunction : report_phase

`endif // STD_ARB_MONITOR_SVH
