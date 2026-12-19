//------------------------------------------------------------------------------
//
// CLASS: std_cdc_sync_monitor
//
// Passive dual-clock UVM monitor for `W`-bit, `STAGES`-stage synchronizers
// connected via <std_cdc_sync_if #(W, STAGES)>. Spawns concurrent `src_clk`
// and `dst_clk` sampling threads via `fork ... join` in `run_phase`, checking
// Gray-code single-bit transitions, minimum source/destination pulse stability,
// source X propagation, and per-bit metastability skew telemetry.
//
// Example:
//| std_cdc_sync_monitor #(4, 2) sync_mon;
//| sync_mon = std_cdc_sync_monitor #(4, 2)::type_id::create("sync_mon", this);
//| sync_mon.set_vif(u_sync_if);
//| sync_mon.set_mode(STD_CDC_GRAY_BUS);
//
// CONTRACT
//   * [sync_mon.gray] In `STD_CDC_GRAY_BUS` mode, reports
//     `STD_CDC_GRAY_VIOLATION` `UVM_ERROR` out of reset whenever
//     `(src_sig !== prev_src_sig) && !$onehot0(src_sig ^ prev_src_sig)` on
//     `@(posedge src_clk)`.
//   * [sync_mon.glitch] Reports `STD_CDC_GLITCH_PULSE` `UVM_ERROR` if a
//     post-reset `src_sig` transition is followed by another transition before
//     holding stable for at least `min_src_hold_cycles` `src_clk` edges
//     (default `2`) or, when `check_dst_capture` is `1'b1`, before at least
//     `min_dst_edges` `dst_clk` rising edges (default `1`) have sampled the
//     held state.
//   * [sync_mon.src_x] Reports `STD_CDC_SRC_X` `UVM_ERROR` out of reset when
//     `$isunknown(src_sig)` or when `set_x_inject(1'b1)` is armed for 2-state
//     simulator fault verification.
//   * [sync_mon.report] Broadcasts <std_cdc_item #(W)> on `ap` for every
//     destination transition and logs source/destination transition counts,
//     Gray checks, and jitter skew observations in `report_phase` under
//     `"STD_CDC"`.
//
//------------------------------------------------------------------------------

`ifndef STD_CDC_SYNC_MONITOR_SVH
`define STD_CDC_SYNC_MONITOR_SVH

//------------------------------------------------------------------------------
// Class: std_cdc_sync_monitor
//
// Dual-clock synchronizer protocol checker and metastability skew monitor.
//------------------------------------------------------------------------------
class std_cdc_sync_monitor #(
  int unsigned W      = 32'd4,
  int unsigned STAGES = 32'd2
) extends uvm_monitor;

  `uvm_component_param_utils(std_cdc_sync_monitor #(W, STAGES))

  typedef virtual std_cdc_sync_if #(W, STAGES) vif_t;

  vif_t                                 vif;
  uvm_analysis_port #(std_cdc_item #(W)) ap;

  protected std_cdc_sync_mode_e m_mode;
  protected bit                 m_enabled                   = 1'b1;
  protected bit                 m_check_dst_capture         = 1'b1;
  protected bit                 m_x_inject                  = 1'b0;
  protected int unsigned        m_min_src_hold_cycles       = 32'd2;
  protected int unsigned        m_min_dst_edges             = 32'd1;

  protected bit                 m_src_init                  = 1'b0;
  protected bit                 m_dst_init                  = 1'b0;
  protected bit                 m_has_src_trans             = 1'b0;
  protected bit                 m_src_in_rst_seen           = 1'b0;
  protected logic [W-1:0]       m_prev_src_sig              = '0;
  protected logic [W-1:0]       m_prev_dst_sig              = '0;
  protected int unsigned        m_src_stable_cycles         = 32'd0;
  protected int unsigned        m_dst_edges_since_src_trans = 32'd0;
  protected realtime            m_last_launch_time_ns       = 0.0;

  protected longint unsigned    m_src_transitions           = 64'd0;
  protected longint unsigned    m_dst_transitions           = 64'd0;
  protected longint unsigned    m_gray_checks               = 64'd0;
  protected longint unsigned    m_jitter_skew_count         = 64'd0;
  protected int unsigned        m_reset_count               = 32'd0;
  protected int unsigned        m_error_count               = 32'd0;

  // Function: new
  //
  // Creates a synchronizer monitor named ~name~ under ~parent~, defaulting to
  // `STD_CDC_GRAY_BUS` when `W > 1` and `STD_CDC_SINGLE_BIT` when `W == 1`.
  extern function new(string name = "std_cdc_sync_monitor", uvm_component parent = null);

  // Function: build_phase
  //
  // Constructs `ap` and resolves `vif` from `uvm_config_db` when not preset.
  extern virtual function void build_phase(uvm_phase phase);

  // Task: run_phase
  //
  // Launches concurrent `src_clk` and `dst_clk` monitoring threads via `fork ... join`.
  extern virtual task run_phase(uvm_phase phase);

  // Function: report_phase
  //
  // Emits synchronizer transition, Gray-check, and jitter-skew summary under `"STD_CDC"`.
  extern virtual function void report_phase(uvm_phase phase);

  // Function: set_vif
  //
  // Binds virtual interface handle ~v~ directly to this monitor.
  extern virtual function void set_vif(vif_t v);

  // Function: set_enabled
  //
  // Enables or disables monitoring across both clock domains.
  extern virtual function void set_enabled(bit en);

  // Function: set_mode
  //
  // Configures source transition checking mode (`STD_CDC_SINGLE_BIT` or `STD_CDC_GRAY_BUS`).
  extern virtual function void set_mode(std_cdc_sync_mode_e mode);

  // Function: get_mode
  //
  // Returns the active <std_cdc_sync_mode_e>.
  extern virtual function std_cdc_sync_mode_e get_mode();

  // Function: set_min_src_hold_cycles
  //
  // Sets the minimum `src_clk` edges `src_sig` must hold between transitions (`0` disables).
  extern virtual function void set_min_src_hold_cycles(int unsigned cycles);

  // Function: set_min_dst_edges
  //
  // Sets the minimum `dst_clk` posedges that must sample each held `src_sig` value.
  extern virtual function void set_min_dst_edges(int unsigned edges);

  // Function: set_check_dst_capture
  //
  // Enables or disables destination-edge capture width checking for `STD_CDC_GLITCH_PULSE`.
  extern virtual function void set_check_dst_capture(bit en);

  // Function: set_x_inject
  //
  // Arms or clears synthetic unknown injection on `src_sig` for 2-state simulation tests.
  extern virtual function void set_x_inject(bit en);

  // Function: get_src_transitions
  //
  // Returns total post-reset source-domain signal transitions observed.
  extern virtual function longint unsigned get_src_transitions();

  // Function: get_dst_transitions
  //
  // Returns total post-reset destination-domain signal transitions observed.
  extern virtual function longint unsigned get_dst_transitions();

  // Function: get_gray_checks
  //
  // Returns cumulative `STD_CDC_GRAY_BUS` transition checks evaluated.
  extern virtual function longint unsigned get_gray_checks();

  // Function: get_jitter_skew_count
  //
  // Returns cumulative `dst_clk` edges where `std_cdc_sync_if` injected `+1` cycle skew.
  extern virtual function longint unsigned get_jitter_skew_count();

  // Function: get_error_count
  //
  // Returns cumulative protocol errors reported by this monitor.
  extern virtual function int unsigned get_error_count();

  // Function: get_reset_count
  //
  // Returns cumulative source reset episodes observed on `vif.src_rst_n`.
  extern virtual function int unsigned get_reset_count();

  extern protected virtual task m_monitor_src();
  extern protected virtual task m_monitor_dst();
  extern protected virtual function void m_sample_src_active(
    realtime      edge_t,
    logic [W-1:0] pre_sig,
    logic [W-1:0] post_sig
  );
  extern protected virtual function void m_check_src_transition(
    realtime      edge_t,
    logic [W-1:0] post_sig
  );
  extern protected virtual function void m_sample_dst_active(
    realtime      edge_t,
    logic [W-1:0] pre_sig,
    logic [W-1:0] post_sig
  );
  extern protected virtual function void m_handle_src_reset();
  extern protected virtual function void m_handle_dst_reset();
  extern protected virtual function void m_report_err(string id, string msg);

endclass : std_cdc_sync_monitor

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes default synchronizer mode based on bus width W.
function std_cdc_sync_monitor::new(
  string        name   = "std_cdc_sync_monitor",
  uvm_component parent = null
);
  super.new(name, parent);
  m_mode = (W > 32'd1) ? STD_CDC_GRAY_BUS : STD_CDC_SINGLE_BIT;
endfunction : new

// Constructs analysis port and resolves optional vif from uvm_config_db.
function void std_cdc_sync_monitor::build_phase(uvm_phase phase);
  vif_t cfg_vif;
  super.build_phase(phase);
  ap = new("ap", this);
  if (vif == null) begin
    if (uvm_config_db#(vif_t)::get(this, "", STD_CDC_VIF_KEY, cfg_vif)) begin
      vif = cfg_vif;
    end
  end
endfunction : build_phase

// Binds virtual interface handle.
function void std_cdc_sync_monitor::set_vif(vif_t v);
  vif = v;
endfunction : set_vif

// Enables or disables sampling and clears transient hold state when disabled.
function void std_cdc_sync_monitor::set_enabled(bit en);
  m_enabled = en;
  if (!en) begin
    m_src_init                  = 1'b0;
    m_dst_init                  = 1'b0;
    m_has_src_trans             = 1'b0;
    m_src_stable_cycles         = 32'd0;
    m_dst_edges_since_src_trans = 32'd0;
  end
endfunction : set_enabled

// Configures source protocol checking mode.
function void std_cdc_sync_monitor::set_mode(std_cdc_sync_mode_e mode);
  m_mode = mode;
endfunction : set_mode

// Returns active source protocol checking mode.
function std_cdc_sync_mode_e std_cdc_sync_monitor::get_mode();
  return m_mode;
endfunction : get_mode

// Configures minimum source hold cycles between transitions.
function void std_cdc_sync_monitor::set_min_src_hold_cycles(int unsigned cycles);
  m_min_src_hold_cycles = cycles;
endfunction : set_min_src_hold_cycles

// Configures minimum destination sampling edges per held source value.
function void std_cdc_sync_monitor::set_min_dst_edges(int unsigned edges);
  m_min_dst_edges = edges;
endfunction : set_min_dst_edges

// Enables or disables destination-capture pulse width checking.
function void std_cdc_sync_monitor::set_check_dst_capture(bit en);
  m_check_dst_capture = en;
endfunction : set_check_dst_capture

// Arms or clears synthetic X fault injection on src_sig.
function void std_cdc_sync_monitor::set_x_inject(bit en);
  m_x_inject = en;
endfunction : set_x_inject

// Returns cumulative source transitions.
function longint unsigned std_cdc_sync_monitor::get_src_transitions();
  return m_src_transitions;
endfunction : get_src_transitions

// Returns cumulative destination transitions.
function longint unsigned std_cdc_sync_monitor::get_dst_transitions();
  return m_dst_transitions;
endfunction : get_dst_transitions

// Returns cumulative Gray-bus checks evaluated.
function longint unsigned std_cdc_sync_monitor::get_gray_checks();
  return m_gray_checks;
endfunction : get_gray_checks

// Returns cumulative injected per-bit metastability skew cycles observed.
function longint unsigned std_cdc_sync_monitor::get_jitter_skew_count();
  return m_jitter_skew_count;
endfunction : get_jitter_skew_count

// Returns cumulative protocol error count.
function int unsigned std_cdc_sync_monitor::get_error_count();
  return m_error_count;
endfunction : get_error_count

// Returns cumulative source reset count.
function int unsigned std_cdc_sync_monitor::get_reset_count();
  return m_reset_count;
endfunction : get_reset_count

// Increments error counter and emits UVM_ERROR with id.
function void std_cdc_sync_monitor::m_report_err(string id, string msg);
  m_error_count++;
  uvm_report_error(id, msg, UVM_NONE, `__FILE__, `__LINE__);
endfunction : m_report_err

// Clears source-side tracking state during active-low src_rst_n.
function void std_cdc_sync_monitor::m_handle_src_reset();
  if (!m_src_in_rst_seen) begin
    m_reset_count++;
    m_src_in_rst_seen = 1'b1;
  end
  m_src_init                  = 1'b0;
  m_has_src_trans             = 1'b0;
  m_src_stable_cycles         = 32'd0;
  m_dst_edges_since_src_trans = 32'd0;
endfunction : m_handle_src_reset

// Clears destination-side baseline during active-low dst_rst_n.
function void std_cdc_sync_monitor::m_handle_dst_reset();
  m_dst_init = 1'b0;
endfunction : m_handle_dst_reset

// Evaluates glitch hold bounds and Gray-code legality on a source transition.
function void std_cdc_sync_monitor::m_check_src_transition(
  realtime      edge_t,
  logic [W-1:0] post_sig
);
  if (m_has_src_trans) begin
    bit src_short;
    bit dst_short;
    src_short = (m_min_src_hold_cycles > 32'd0) &&
                (m_src_stable_cycles < m_min_src_hold_cycles);
    dst_short = m_check_dst_capture &&
                (m_min_dst_edges > 32'd0) &&
                (m_dst_edges_since_src_trans < m_min_dst_edges);
    if (src_short || dst_short) begin
      string msg;
      msg = $sformatf(
        "[%s] Glitch on src_sig ('h%0h->'h%0h): src_hold=%0d/%0d dst_edges=%0d/%0d at %0.3f ns",
        get_full_name(), m_prev_src_sig, post_sig,
        m_src_stable_cycles, m_min_src_hold_cycles,
        m_dst_edges_since_src_trans, m_min_dst_edges, edge_t);
      m_report_err("STD_CDC_GLITCH_PULSE", msg);
    end
  end

  if (m_mode == STD_CDC_GRAY_BUS) begin
    m_gray_checks++;
    if (!$onehot0(post_sig ^ m_prev_src_sig)) begin
      string msg;
      msg = $sformatf(
        "[%s] Gray violation on src_sig: 'b%0b -> 'b%0b (xor='b%0b) at %0.3f ns",
        get_full_name(), m_prev_src_sig, post_sig,
        (post_sig ^ m_prev_src_sig), edge_t);
      m_report_err("STD_CDC_GRAY_VIOLATION", msg);
    end
  end

  m_src_transitions++;
  m_prev_src_sig              = post_sig;
  m_has_src_trans             = 1'b1;
  m_src_stable_cycles         = 32'd1;
  m_dst_edges_since_src_trans = 32'd0;
  m_last_launch_time_ns       = edge_t;
endfunction : m_check_src_transition

// Processes one post-reset source clock sample.
function void std_cdc_sync_monitor::m_sample_src_active(
  realtime      edge_t,
  logic [W-1:0] pre_sig,
  logic [W-1:0] post_sig
);
  m_src_in_rst_seen = 1'b0;
  if (!m_src_init) begin
    m_prev_src_sig = pre_sig;
    m_src_init     = 1'b1;
  end

  if ($isunknown(post_sig) || m_x_inject) begin
    m_report_err("STD_CDC_SRC_X",
      $sformatf("[%s] Unknown/X detected on src_sig='b%0b at %0.3f ns",
        get_full_name(), post_sig, edge_t));
    return;
  end

  if (post_sig !== m_prev_src_sig) begin
    m_check_src_transition(edge_t, post_sig);
  end else if (m_has_src_trans) begin
    m_src_stable_cycles++;
  end
endfunction : m_sample_src_active

// Processes one post-reset destination clock sample.
function void std_cdc_sync_monitor::m_sample_dst_active(
  realtime      edge_t,
  logic [W-1:0] pre_sig,
  logic [W-1:0] post_sig
);
  if (!m_dst_init) begin
    m_prev_dst_sig = pre_sig;
    m_dst_init     = 1'b1;
  end

  if (vif.jitter_en && (vif.meta_hold_q != '0)) begin
    m_jitter_skew_count++;
  end

  if (post_sig !== m_prev_dst_sig) begin
    std_cdc_item #(W) item;
    m_dst_transitions++;
    m_prev_dst_sig       = post_sig;
    item                 = std_cdc_item#(W)::type_id::create("item");
    item.data            = post_sig;
    item.launch_time_ns  = m_last_launch_time_ns;
    item.capture_time_ns = edge_t;
    item.src_hold_cycles = m_src_stable_cycles;
    ap.write(item);
  end
endfunction : m_sample_dst_active

// Monitors src_sig on src_clk for X, glitch pulses, and Gray-code violations.
task std_cdc_sync_monitor::m_monitor_src();
  forever begin
    realtime      edge_t;
    logic         pre_rst_n;
    logic [W-1:0] pre_sig;

    @(posedge vif.src_clk);
    edge_t    = $realtime;
    pre_rst_n = vif.src_rst_n;
    pre_sig   = vif.src_sig;
    #1ps;

    if (!m_enabled) begin
      continue;
    end
    if ((pre_rst_n === 1'b0) || (vif.src_rst_n === 1'b0)) begin
      m_handle_src_reset();
    end else begin
      m_sample_src_active(edge_t, pre_sig, vif.src_sig);
    end
  end
endtask : m_monitor_src

// Monitors dst_sig and metastability skew telemetry on dst_clk.
task std_cdc_sync_monitor::m_monitor_dst();
  forever begin
    realtime      edge_t;
    logic         pre_rst_n;
    logic [W-1:0] pre_sig;

    @(posedge vif.dst_clk);
    edge_t    = $realtime;
    pre_rst_n = vif.dst_rst_n;
    pre_sig   = vif.dst_sig;
    if (m_enabled && (pre_rst_n === 1'b1) && m_has_src_trans) begin
      m_dst_edges_since_src_trans++;
    end
    #1ps;

    if (!m_enabled) begin
      continue;
    end
    if ((pre_rst_n === 1'b0) || (vif.dst_rst_n === 1'b0)) begin
      m_handle_dst_reset();
    end else begin
      m_sample_dst_active(edge_t, pre_sig, vif.dst_sig);
    end
  end
endtask : m_monitor_dst

// Forks asynchronous source and destination clock monitors.
task std_cdc_sync_monitor::run_phase(uvm_phase phase);
  super.run_phase(phase);
  if (vif == null) begin
    uvm_report_fatal("STD_CDC_VIF",
      $sformatf("[%s] Null std_cdc_sync_if virtual interface handle", get_full_name()),
      UVM_NONE, `__FILE__, `__LINE__);
    return;
  end
  fork
    m_monitor_src();
    m_monitor_dst();
  join
endtask : run_phase

// Emits synchronizer telemetry summary under STD_CDC.
function void std_cdc_sync_monitor::report_phase(uvm_phase phase);
  string summary;
  super.report_phase(phase);
  if (uvm_report_enabled(UVM_LOW, UVM_INFO, "STD_CDC") == 0) begin
    return;
  end
  summary = $sformatf(
    "[%s] Sync Summary (mode=%s src=%0d dst=%0d gray=%0d skews=%0d resets=%0d errors=%0d)",
    get_full_name(), m_mode.name(), m_src_transitions, m_dst_transitions,
    m_gray_checks, m_jitter_skew_count, m_reset_count, m_error_count);
  uvm_report_info("STD_CDC", summary, UVM_LOW, `__FILE__, `__LINE__);
endfunction : report_phase

`endif // STD_CDC_SYNC_MONITOR_SVH
