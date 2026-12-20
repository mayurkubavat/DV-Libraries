//------------------------------------------------------------------------------
//
// CLASS: std_cdc_mcp_monitor
//
// Passive dual-clock UVM monitor for `W`-bit Multi-Cycle Path (MCP) crossings
// connected via <std_cdc_mcp_if #(W)>. Supports both `STD_CDC_FOUR_PHASE`
// (level return-to-zero) and `STD_CDC_TWO_PHASE` (toggle) handshakes across
// asynchronous `src_clk` and `dst_clk` domains, checking source payload
// stability while in flight, request/acknowledge protocol legality, and exact
// destination payload capture on `dst_load`.
//
// Example:
//| std_cdc_mcp_monitor #(32) mcp_mon;
//| mcp_mon = std_cdc_mcp_monitor #(32)::type_id::create("mcp_mon", this);
//| mcp_mon.set_vif(u_mcp_if);
//| mcp_mon.set_mode(STD_CDC_FOUR_PHASE);
//
// CONTRACT
//   * [mcp_mon.stability] Reports `STD_CDC_MCP_DATA_UNSTABLE` `UVM_ERROR` if
//     `src_data !== launched_data` on `@(posedge src_clk)` while a transfer is
//     in flight (`in_flight == 1'b1`, from `src_req` launch until `src_ack`
//     completes the forward handshake in `src_clk`).
//   * [mcp_mon.proto] Reports `STD_CDC_MCP_REQ_PROTO` `UVM_ERROR` in
//     `STD_CDC_FOUR_PHASE` mode when `src_req` drops `1->0` before
//     `src_ack === 1'b1` or rises `0->1` while `src_ack === 1'b1`, and in
//     `STD_CDC_TWO_PHASE` mode when `src_req` toggles again while
//     `src_req !== src_ack`.
//   * [mcp_mon.capture] On `@(posedge dst_clk)` when `(dst_rst_n === 1'b1) &&
//     (dst_load === 1'b1)`, requires an active launch where pre-edge `src_data`
//     equals `launched_data` and post-NBA `dst_data` latches `launched_data`;
//     otherwise reports `STD_CDC_MCP_DATA_MISMATCH` `UVM_ERROR`.
//   * [mcp_mon.ap] Publishes <std_cdc_item #(W)> on `ap` for every verified
//     `dst_load` capture and logs transfer count and min/max crossing latency
//     in `report_phase` under `"STD_CDC"`.
//
//------------------------------------------------------------------------------

`ifndef STD_CDC_MCP_MONITOR_SVH
`define STD_CDC_MCP_MONITOR_SVH

//------------------------------------------------------------------------------
// Class: std_cdc_mcp_monitor
//
// Dual-clock 4-phase and 2-phase Multi-Cycle Path handshake monitor.
//------------------------------------------------------------------------------
class std_cdc_mcp_monitor #(int unsigned W = 32'd32) extends uvm_monitor;

  `uvm_component_param_utils(std_cdc_mcp_monitor #(W))

  typedef virtual std_cdc_mcp_if #(W) vif_t;

  vif_t                                 vif;
  uvm_analysis_port #(std_cdc_item #(W)) ap;

  protected std_cdc_mcp_mode_e  m_mode            = STD_CDC_FOUR_PHASE;
  protected bit                 m_enabled         = 1'b1;
  protected std_cdc_mcp_phase_e m_phase           = STD_CDC_MCP_IDLE;
  protected bit                 m_src_init        = 1'b0;
  protected bit                 m_src_in_rst_seen = 1'b0;
  protected bit                 m_in_flight       = 1'b0;
  protected bit                 m_has_launched    = 1'b0;
  protected logic               m_prev_src_req    = 1'b0;
  protected logic [W-1:0]       m_launched_data   = '0;
  protected realtime            m_launch_time_ns  = 0.0;
  protected int unsigned        m_src_hold_cycles = 32'd0;

  protected longint unsigned    m_transfer_count  = 64'd0;
  protected realtime            m_min_latency_ns  = 0.0;
  protected realtime            m_max_latency_ns  = 0.0;
  protected int unsigned        m_reset_count     = 32'd0;
  protected int unsigned        m_error_count     = 32'd0;

  // Function: new
  //
  // Creates an MCP monitor named ~name~ under ~parent~, defaulting to `STD_CDC_FOUR_PHASE`.
  extern function new(string name = "std_cdc_mcp_monitor", uvm_component parent = null);

  // Function: build_phase
  //
  // Constructs `ap` and resolves `vif` from `uvm_config_db` when not preset.
  extern virtual function void build_phase(uvm_phase phase);

  // Task: run_phase
  //
  // Launches concurrent `src_clk` and `dst_clk` MCP monitoring threads via `fork ... join`.
  extern virtual task run_phase(uvm_phase phase);

  // Function: report_phase
  //
  // Logs verified MCP transfer count and min/max crossing latency under `"STD_CDC"`.
  extern virtual function void report_phase(uvm_phase phase);

  // Function: set_vif
  //
  // Binds virtual interface handle ~v~ directly to this monitor.
  extern virtual function void set_vif(vif_t v);

  // Function: set_enabled
  //
  // Enables or disables MCP handshake monitoring across both clock domains.
  extern virtual function void set_enabled(bit en);

  // Function: set_mode
  //
  // Selects `STD_CDC_FOUR_PHASE` or `STD_CDC_TWO_PHASE` handshake checking and resets FSM state.
  extern virtual function void set_mode(std_cdc_mcp_mode_e mode);

  // Function: get_mode
  //
  // Returns the configured <std_cdc_mcp_mode_e>.
  extern virtual function std_cdc_mcp_mode_e get_mode();

  // Function: get_transfer_count
  //
  // Returns cumulative verified MCP transfers captured on `dst_load`.
  extern virtual function longint unsigned get_transfer_count();

  // Function: get_min_latency_ns
  //
  // Returns minimum observed `src_clk` launch to `dst_clk` capture latency in ns.
  extern virtual function realtime get_min_latency_ns();

  // Function: get_max_latency_ns
  //
  // Returns maximum observed `src_clk` launch to `dst_clk` capture latency in ns.
  extern virtual function realtime get_max_latency_ns();

  // Function: get_error_count
  //
  // Returns cumulative protocol and data-integrity errors reported by this monitor.
  extern virtual function int unsigned get_error_count();

  // Function: get_reset_count
  //
  // Returns cumulative source reset episodes observed on `vif.src_rst_n`.
  extern virtual function int unsigned get_reset_count();

  extern protected virtual task m_monitor_src();
  extern protected virtual task m_monitor_dst();
  extern protected virtual function void m_record_four_phase_launch(
    realtime      edge_t,
    logic         post_ack,
    logic [W-1:0] post_data
  );
  extern protected virtual function void m_step_four_phase_ack_hi(
    realtime      edge_t,
    logic         pre_ack,
    logic         post_req,
    logic         post_ack,
    logic [W-1:0] post_data
  );
  extern protected virtual function void m_step_four_phase(
    realtime      edge_t,
    logic         pre_ack,
    logic         post_req,
    logic         post_ack,
    logic [W-1:0] post_data
  );
  extern protected virtual function void m_step_two_phase(
    realtime      edge_t,
    logic         post_req,
    logic         post_ack,
    logic [W-1:0] post_data
  );
  extern protected virtual function void m_verify_dst_capture(
    realtime      edge_t,
    logic [W-1:0] pre_src_data
  );
  extern protected virtual function void m_reset_state();
  extern protected virtual function void m_report_err(string id, string msg);

endclass : std_cdc_mcp_monitor

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes MCP monitor with default 4-phase mode.
function std_cdc_mcp_monitor::new(
  string        name   = "std_cdc_mcp_monitor",
  uvm_component parent = null
);
  super.new(name, parent);
endfunction : new

// Constructs analysis port and fetches optional vif from uvm_config_db.
function void std_cdc_mcp_monitor::build_phase(uvm_phase phase);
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
function void std_cdc_mcp_monitor::set_vif(vif_t v);
  vif = v;
endfunction : set_vif

// Enables or disables MCP checking and clears in-flight state on disable.
function void std_cdc_mcp_monitor::set_enabled(bit en);
  m_enabled = en;
  if (!en) begin
    m_reset_state();
  end
endfunction : set_enabled

// Configures 4-phase or 2-phase handshake mode and resets transient state.
function void std_cdc_mcp_monitor::set_mode(std_cdc_mcp_mode_e mode);
  m_mode = mode;
  m_reset_state();
endfunction : set_mode

// Returns active handshake mode.
function std_cdc_mcp_mode_e std_cdc_mcp_monitor::get_mode();
  return m_mode;
endfunction : get_mode

// Returns verified MCP capture count.
function longint unsigned std_cdc_mcp_monitor::get_transfer_count();
  return m_transfer_count;
endfunction : get_transfer_count

// Returns minimum crossing latency in nanoseconds.
function realtime std_cdc_mcp_monitor::get_min_latency_ns();
  return m_min_latency_ns;
endfunction : get_min_latency_ns

// Returns maximum crossing latency in nanoseconds.
function realtime std_cdc_mcp_monitor::get_max_latency_ns();
  return m_max_latency_ns;
endfunction : get_max_latency_ns

// Returns cumulative error count.
function int unsigned std_cdc_mcp_monitor::get_error_count();
  return m_error_count;
endfunction : get_error_count

// Returns cumulative source reset count.
function int unsigned std_cdc_mcp_monitor::get_reset_count();
  return m_reset_count;
endfunction : get_reset_count

// Increments error counter and emits UVM_ERROR with id.
function void std_cdc_mcp_monitor::m_report_err(string id, string msg);
  m_error_count++;
  uvm_report_error(id, msg, UVM_NONE, `__FILE__, `__LINE__);
endfunction : m_report_err

// Clears transient source/destination handshake tracking state.
function void std_cdc_mcp_monitor::m_reset_state();
  m_phase           = STD_CDC_MCP_IDLE;
  m_src_init        = 1'b0;
  m_in_flight       = 1'b0;
  m_has_launched    = 1'b0;
  m_prev_src_req    = 1'b0;
  m_src_hold_cycles = 32'd0;
endfunction : m_reset_state

// Captures launch metadata when 4-phase src_req asserts.
function void std_cdc_mcp_monitor::m_record_four_phase_launch(
  realtime      edge_t,
  logic         post_ack,
  logic [W-1:0] post_data
);
  m_launched_data   = post_data;
  m_launch_time_ns  = edge_t;
  m_src_hold_cycles = 32'd1;
  m_has_launched    = 1'b1;
  m_in_flight       = (post_ack !== 1'b1);
  m_phase           = (post_ack === 1'b1) ? STD_CDC_MCP_WAIT_REQ_LO
                                          : STD_CDC_MCP_WAIT_ACK_HI;
endfunction : m_record_four_phase_launch

// Checks 4-phase in-flight stability and premature src_req drop while awaiting ack=1.
function void std_cdc_mcp_monitor::m_step_four_phase_ack_hi(
  realtime      edge_t,
  logic         pre_ack,
  logic         post_req,
  logic         post_ack,
  logic [W-1:0] post_data
);
  if (post_req === 1'b0) begin
    if (pre_ack !== 1'b1) begin
      m_report_err("STD_CDC_MCP_REQ_PROTO",
        $sformatf("[%s] 4-phase src_req dropped 1->0 before src_ack=1 at %0.3f ns",
          get_full_name(), edge_t));
    end
    m_in_flight = 1'b0;
    m_phase     = (post_ack === 1'b1) ? STD_CDC_MCP_WAIT_ACK_LO
                                      : STD_CDC_MCP_IDLE;
    return;
  end

  m_src_hold_cycles++;
  if (post_data !== m_launched_data) begin
    m_report_err("STD_CDC_MCP_DATA_UNSTABLE",
      $sformatf("[%s] 4-phase src_data changed in flight ('h%0h->'h%0h) at %0.3f ns",
        get_full_name(), m_launched_data, post_data, edge_t));
  end
  if (post_ack === 1'b1) begin
    m_in_flight = 1'b0;
    m_phase     = STD_CDC_MCP_WAIT_REQ_LO;
  end
endfunction : m_step_four_phase_ack_hi

// Advances 4-phase level return-to-zero source-domain FSM.
function void std_cdc_mcp_monitor::m_step_four_phase(
  realtime      edge_t,
  logic         pre_ack,
  logic         post_req,
  logic         post_ack,
  logic [W-1:0] post_data
);
  case (m_phase)
    STD_CDC_MCP_IDLE: begin
      if (post_req === 1'b1) begin
        if ((pre_ack === 1'b1) || (post_ack === 1'b1)) begin
          m_report_err("STD_CDC_MCP_REQ_PROTO",
            $sformatf("[%s] 4-phase src_req rose 0->1 while src_ack=1 at %0.3f ns",
              get_full_name(), edge_t));
        end
        m_record_four_phase_launch(edge_t, post_ack, post_data);
      end
    end

    STD_CDC_MCP_WAIT_ACK_HI: begin
      m_step_four_phase_ack_hi(edge_t, pre_ack, post_req, post_ack, post_data);
    end

    STD_CDC_MCP_WAIT_REQ_LO: begin
      if (post_data === m_launched_data) begin
        m_src_hold_cycles++;
      end
      if (post_req === 1'b0) begin
        m_phase = (post_ack === 1'b0) ? STD_CDC_MCP_IDLE
                                      : STD_CDC_MCP_WAIT_ACK_LO;
      end
    end

    STD_CDC_MCP_WAIT_ACK_LO: begin
      if (post_req === 1'b1) begin
        if (pre_ack === 1'b1) begin
          m_report_err("STD_CDC_MCP_REQ_PROTO",
            $sformatf("[%s] 4-phase src_req rose 0->1 before RTZ src_ack=0 at %0.3f ns",
              get_full_name(), edge_t));
        end
        m_record_four_phase_launch(edge_t, post_ack, post_data);
      end else if (post_ack === 1'b0) begin
        m_phase = STD_CDC_MCP_IDLE;
      end
    end

    default: begin
      m_phase = STD_CDC_MCP_IDLE;
    end
  endcase
endfunction : m_step_four_phase

// Advances 2-phase toggle source-domain FSM and checks stability/protocol.
function void std_cdc_mcp_monitor::m_step_two_phase(
  realtime      edge_t,
  logic         post_req,
  logic         post_ack,
  logic [W-1:0] post_data
);
  if (!m_in_flight) begin
    if (post_req !== m_prev_src_req) begin
      m_prev_src_req    = post_req;
      m_launched_data   = post_data;
      m_launch_time_ns  = edge_t;
      m_src_hold_cycles = 32'd1;
      m_has_launched    = 1'b1;
      m_in_flight       = (post_ack !== post_req);
    end
    return;
  end

  if (post_req !== m_prev_src_req) begin
    m_report_err("STD_CDC_MCP_REQ_PROTO",
      $sformatf("[%s] 2-phase src_req re-toggled ('b%0b->'b%0b) while src_ack='b%0b at %0.3f ns",
        get_full_name(), m_prev_src_req, post_req, post_ack, edge_t));
    m_prev_src_req    = post_req;
    m_launched_data   = post_data;
    m_launch_time_ns  = edge_t;
    m_src_hold_cycles = 32'd1;
    m_in_flight       = (post_ack !== post_req);
    return;
  end

  m_src_hold_cycles++;
  if (post_data !== m_launched_data) begin
    m_report_err("STD_CDC_MCP_DATA_UNSTABLE",
      $sformatf("[%s] 2-phase src_data changed in flight ('h%0h->'h%0h) at %0.3f ns",
        get_full_name(), m_launched_data, post_data, edge_t));
  end
  if (post_ack === post_req) begin
    m_in_flight = 1'b0;
  end
endfunction : m_step_two_phase

// Verifies destination payload capture when dst_load is asserted on dst_clk.
function void std_cdc_mcp_monitor::m_verify_dst_capture(
  realtime      edge_t,
  logic [W-1:0] pre_src_data
);
  std_cdc_item #(W) item;
  realtime          lat_ns;

  if (!m_has_launched ||
      (pre_src_data !== m_launched_data) ||
      (vif.dst_data !== m_launched_data)) begin
    string msg;
    msg = $sformatf(
      "[%s] Capture mismatch at %0.3f ns: launched='h%0h src='h%0h dst='h%0h",
      get_full_name(), edge_t, m_launched_data, pre_src_data, vif.dst_data);
    m_report_err("STD_CDC_MCP_DATA_MISMATCH", msg);
    return;
  end

  lat_ns = edge_t - m_launch_time_ns;
  if ((m_transfer_count == 64'd0) || (lat_ns < m_min_latency_ns)) begin
    m_min_latency_ns = lat_ns;
  end
  if ((m_transfer_count == 64'd0) || (lat_ns > m_max_latency_ns)) begin
    m_max_latency_ns = lat_ns;
  end
  m_transfer_count++;

  item                 = std_cdc_item#(W)::type_id::create("item");
  item.data            = vif.dst_data;
  item.launch_time_ns  = m_launch_time_ns;
  item.capture_time_ns = edge_t;
  item.src_hold_cycles = m_src_hold_cycles;
  ap.write(item);
endfunction : m_verify_dst_capture

// Samples source-domain MCP handshake signals on src_clk.
task std_cdc_mcp_monitor::m_monitor_src();
  forever begin
    realtime edge_t;
    logic    pre_rst_n;
    logic    pre_req;
    logic    pre_ack;

    @(posedge vif.src_clk);
    edge_t    = $realtime;
    pre_rst_n = vif.src_rst_n;
    pre_req   = vif.src_req;
    pre_ack   = vif.src_ack;
    #1ps;

    if (!m_enabled) begin
      continue;
    end
    if ((pre_rst_n === 1'b0) || (vif.src_rst_n === 1'b0)) begin
      if (!m_src_in_rst_seen) begin
        m_reset_count++;
        m_src_in_rst_seen = 1'b1;
      end
      m_reset_state();
      continue;
    end

    m_src_in_rst_seen = 1'b0;
    if (!m_src_init) begin
      m_prev_src_req = pre_req;
      m_src_init     = 1'b1;
    end

    if (m_mode == STD_CDC_FOUR_PHASE) begin
      m_step_four_phase(edge_t, pre_ack, vif.src_req, vif.src_ack, vif.src_data);
    end else begin
      m_step_two_phase(edge_t, vif.src_req, vif.src_ack, vif.src_data);
    end
  end
endtask : m_monitor_src

// Samples destination-domain dst_load captures on dst_clk.
task std_cdc_mcp_monitor::m_monitor_dst();
  forever begin
    realtime      edge_t;
    logic         pre_rst_n;
    logic         pre_load;
    logic [W-1:0] pre_src_data;

    @(posedge vif.dst_clk);
    edge_t       = $realtime;
    pre_rst_n    = vif.dst_rst_n;
    pre_load     = vif.dst_load;
    pre_src_data = vif.src_data;
    #1ps;

    if (m_enabled && (pre_rst_n === 1'b1) && (vif.dst_rst_n === 1'b1) &&
        (pre_load === 1'b1)) begin
      m_verify_dst_capture(edge_t, pre_src_data);
    end
  end
endtask : m_monitor_dst

// Forks asynchronous source and destination MCP monitor coroutines.
task std_cdc_mcp_monitor::run_phase(uvm_phase phase);
  super.run_phase(phase);
  if (vif == null) begin
    uvm_report_fatal("STD_CDC_VIF",
      $sformatf("[%s] Null std_cdc_mcp_if virtual interface handle", get_full_name()),
      UVM_NONE, `__FILE__, `__LINE__);
    return;
  end
  fork
    m_monitor_src();
    m_monitor_dst();
  join
endtask : run_phase

// Emits MCP transfer count and latency summary under STD_CDC.
function void std_cdc_mcp_monitor::report_phase(uvm_phase phase);
  string summary;
  super.report_phase(phase);
  if (uvm_report_enabled(UVM_LOW, UVM_INFO, "STD_CDC") == 0) begin
    return;
  end
  summary = $sformatf(
    "[%s] MCP Summary (mode=%s xfers=%0d min_lat=%0.3fns max_lat=%0.3fns resets=%0d errors=%0d)",
    get_full_name(), m_mode.name(), m_transfer_count,
    m_min_latency_ns, m_max_latency_ns, m_reset_count, m_error_count);
  uvm_report_info("STD_CDC", summary, UVM_LOW, `__FILE__, `__LINE__);
endfunction : report_phase

`endif // STD_CDC_MCP_MONITOR_SVH
