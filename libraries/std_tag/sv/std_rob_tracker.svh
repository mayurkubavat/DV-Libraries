//------------------------------------------------------------------------------
//
// CLASS: std_rob_tracker
//
// Parameterized monitor and scoreboard reorder-buffer (ROB) tracker pairing
// typed in-flight requests (`REQ_T`) with completions (`RSP_T`) by
// <std_tag_id_t>. Supports both unique-active-ID protocols (PCIe/CHI/MSHR) and
// multi-outstanding-per-ID FIFO protocols (AXI ARID/AWID), optional global
// in-order retirement enforcement, cycle-accurate age timeout sweeps, and EOT
// quiescence leak verification.
//
// Example:
//| std_rob_tracker #(axi_req_t, axi_rsp_t) rob;
//| rob = std_rob_tracker #(axi_req_t, axi_rsp_t)::type_id::create("rob");
//| rob.configure(STD_TAG_OOO, 1'b1);
//| void'(rob.issue(tag, req, cur_cycle));
//| void'(rob.complete(tag, rsp, cur_cycle, matched_req, latency));
//| void'(rob.check_quiescent());
//
// CONTRACT
//   * [rob.issue] <issue> appends `(tag, req, cycle)` in global issue order.
//     When `allow_dup_tag == 0` (default), issuing an already-active `tag`
//     reports `STD_TAG_DUP_ISSUE` `UVM_ERROR` and leaves the existing entry
//     intact; when `allow_dup_tag == 1`, multiple requests on the same `tag`
//     retire in per-tag FIFO order.
//   * [rob.complete] <complete> matches the oldest in-flight request for `tag`,
//     computes `latency = cycle - issue_cycle`, reports `STD_TAG_PHANTOM`
//     `UVM_ERROR` if `tag` is idle, and reports `STD_TAG_ORDER` `UVM_ERROR`
//     when `STD_TAG_IN_ORDER` is active and an older global entry remains in
//     flight.
//   * [rob.timeout] <check_timeouts> scans active entries and reports
//     `STD_TAG_TIMEOUT` `UVM_ERROR` once per stalled entry whose age
//     `cur_cycle - issue_cycle` exceeds `max_age_cycles`.
//   * [rob.quiescent] <check_quiescent> reports `STD_TAG_LEAK` `UVM_ERROR` if
//     `in_flight_count() > 0` at end of test.
//
//------------------------------------------------------------------------------

`ifndef STD_ROB_TRACKER_SVH
`define STD_ROB_TRACKER_SVH

//------------------------------------------------------------------------------
// Class: std_rob_tracker
//
// Typed in-flight tag and reorder-buffer tracker for scoreboards and monitors.
//------------------------------------------------------------------------------
class std_rob_tracker #(type REQ_T = int, type RSP_T = int) extends uvm_object;

  `uvm_object_param_utils(std_rob_tracker #(REQ_T, RSP_T))

  typedef REQ_T req_t;
  typedef RSP_T rsp_t;

  typedef struct {
    std_tag_u64_t    seq_num;
    std_tag_id_t     tag;
    REQ_T            req;
    longint unsigned issue_cycle;
    bit              timeout_reported;
  } rob_entry_t;

  protected std_tag_order_e  m_order_mode    = STD_TAG_OOO;
  protected bit              m_allow_dup_tag = 1'b0;
  protected int unsigned     m_max_tags      = 32'd0;
  protected std_tag_u64_t    m_next_seq      = 64'd0;
  protected longint unsigned m_completed_cnt = 64'd0;
  protected longint unsigned m_max_latency   = 64'd0;
  protected longint unsigned m_total_latency = 64'd0;
  protected int unsigned     m_peak_inflight = 32'd0;
  protected int unsigned     m_error_cnt     = 32'd0;
  protected RSP_T            m_last_rsp;
  protected rob_entry_t      m_inflight_q[$];

  // Function: new
  //
  // Creates a reorder-buffer tracker defaulting to `STD_TAG_OOO` and unique-ID
  // collision checking (`allow_dup_tag = 0`).
  extern function new(string name = "std_rob_tracker");

  // Function: configure
  //
  // Configures retirement ~order_mode~, per-tag FIFO queuing ~allow_dup_tag~,
  // optional tag upper bound ~max_tags~ (`0` = unbounded), and resets state.
  extern virtual function void configure(
    std_tag_order_e order_mode    = STD_TAG_OOO,
    bit             allow_dup_tag = 1'b0,
    int unsigned    max_tags      = 32'd0
  );

  // Function: set_order_mode
  //
  // Updates the global retirement ordering policy to ~order_mode~.
  extern virtual function void set_order_mode(std_tag_order_e order_mode);

  // Function: get_order_mode
  //
  // Returns the active <std_tag_order_e> retirement policy.
  extern virtual function std_tag_order_e get_order_mode();

  // Function: set_allow_dup_tag
  //
  // Enables (`1`) or disables (`0`) multiple outstanding requests per tag ID.
  extern virtual function void set_allow_dup_tag(bit allow_dup);

  // Function: get_allow_dup_tag
  //
  // Returns `1` when multi-outstanding per-tag FIFO queuing is enabled.
  extern virtual function bit get_allow_dup_tag();

  // Function: issue
  //
  // Records an issued request ~req~ on ~tag~ at ~cycle~, returning `1` on
  // success or `0` after reporting `STD_TAG_DUP_ISSUE` / `STD_TAG_RANGE`.
  extern virtual function bit issue(
    std_tag_id_t     tag,
    REQ_T            req,
    longint unsigned cycle
  );

  // Function: complete
  //
  // Retires the oldest in-flight request matching ~tag~ with ~rsp~ at ~cycle~,
  // writing ~matched_req~ and ~latency~ and returning `1` when valid.
  extern virtual function bit complete(
    input  std_tag_id_t     tag,
    input  RSP_T            rsp,
    input  longint unsigned cycle,
    output REQ_T            matched_req,
    output longint unsigned latency
  );

  // Function: check_timeouts
  //
  // Scans all active entries at ~cur_cycle~ and reports `STD_TAG_TIMEOUT`
  // `UVM_ERROR` once per stalled entry older than ~max_age_cycles~.
  extern virtual function bit check_timeouts(
    longint unsigned cur_cycle,
    longint unsigned max_age_cycles
  );

  // Function: check_quiescent
  //
  // Verifies zero unretired tags remain in flight at EOT, reporting
  // `STD_TAG_LEAK` `UVM_ERROR` and returning `0` if any remain.
  extern virtual function bit check_quiescent();

  // Function: reset
  //
  // Flushes all in-flight entries for warm or cold protocol reset without
  // erasing cumulative completion or error counters.
  extern virtual function void reset();

  // Function: in_flight_count
  //
  // Returns the current number of unretired transactions in flight.
  extern virtual function int unsigned in_flight_count();

  // Function: completed_count
  //
  // Returns the cumulative count of retired transactions.
  extern virtual function longint unsigned completed_count();

  // Function: max_latency
  //
  // Returns the maximum completion latency observed in cycles.
  extern virtual function longint unsigned max_latency();

  // Function: error_count
  //
  // Returns the cumulative number of ROB protocol errors reported.
  extern virtual function int unsigned error_count();

  // Function: last_rsp
  //
  // Returns the payload of the most recently completed response.
  extern virtual function rsp_t last_rsp();

  // Function: report
  //
  // Emits a concise ROB utilization, latency, and quiescence summary via UVM.
  extern virtual function void report(uvm_verbosity verbosity = UVM_LOW);

  extern protected virtual function int  m_find_oldest_idx(std_tag_id_t tag);
  extern protected virtual function void m_report_err(string id, string msg);

endclass : std_rob_tracker

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes ROB tracker defaults.
function std_rob_tracker::new(string name = "std_rob_tracker");
  RSP_T init_rsp;
  super.new(name);
  m_last_rsp = init_rsp;
endfunction : new

// Configures ROB policy knobs and clears all state and telemetry.
function void std_rob_tracker::configure(
  std_tag_order_e order_mode    = STD_TAG_OOO,
  bit             allow_dup_tag = 1'b0,
  int unsigned    max_tags      = 32'd0
);
  RSP_T init_rsp;
  m_order_mode    = order_mode;
  m_allow_dup_tag = allow_dup_tag;
  m_max_tags      = max_tags;
  m_next_seq      = 64'd0;
  m_completed_cnt = 64'd0;
  m_max_latency   = 64'd0;
  m_total_latency = 64'd0;
  m_peak_inflight = 32'd0;
  m_error_cnt     = 32'd0;
  m_last_rsp      = init_rsp;
  m_inflight_q.delete();
endfunction : configure

// Sets retirement order mode.
function void std_rob_tracker::set_order_mode(std_tag_order_e order_mode);
  m_order_mode = order_mode;
endfunction : set_order_mode

// Returns retirement order mode.
function std_tag_order_e std_rob_tracker::get_order_mode();
  return m_order_mode;
endfunction : get_order_mode

// Sets duplicate active tag mode.
function void std_rob_tracker::set_allow_dup_tag(bit allow_dup);
  m_allow_dup_tag = allow_dup;
endfunction : set_allow_dup_tag

// Returns duplicate active tag mode.
function bit std_rob_tracker::get_allow_dup_tag();
  return m_allow_dup_tag;
endfunction : get_allow_dup_tag

// Increments error counter and logs UVM_ERROR.
function void std_rob_tracker::m_report_err(string id, string msg);
  m_error_cnt++;
  uvm_report_error(id, msg, UVM_NONE, `__FILE__, `__LINE__);
endfunction : m_report_err

// Returns queue index of oldest entry matching tag, or -1 if idle.
function int std_rob_tracker::m_find_oldest_idx(std_tag_id_t tag);
  foreach (m_inflight_q[i]) begin
    if (m_inflight_q[i].tag == tag) begin
      return i;
    end
  end
  return -1;
endfunction : m_find_oldest_idx

// Records an issued transaction in age order.
function bit std_rob_tracker::issue(
  std_tag_id_t     tag,
  REQ_T            req,
  longint unsigned cycle
);
  rob_entry_t  ent;
  int          existing_idx;
  int unsigned cur_inflight;

  if ((m_max_tags > 32'd0) && (tag >= m_max_tags)) begin
    m_report_err("STD_TAG_RANGE",
      $sformatf("[%s] issue(tag=%0d) at cycle %0d exceeds max_tags=%0d",
        get_name(), tag, cycle, m_max_tags));
    return 1'b0;
  end

  existing_idx = m_find_oldest_idx(tag);
  if (!m_allow_dup_tag && (existing_idx >= 0)) begin
    m_report_err("STD_TAG_DUP_ISSUE",
      $sformatf("[%s] Duplicate issue on active tag=%0d at cycle %0d (issued at cycle %0d)",
        get_name(), tag, cycle, m_inflight_q[existing_idx].issue_cycle));
    return 1'b0;
  end

  ent.seq_num          = m_next_seq;
  ent.tag              = tag;
  ent.req              = req;
  ent.issue_cycle      = cycle;
  ent.timeout_reported = 1'b0;
  m_next_seq++;
  m_inflight_q.push_back(ent);

  cur_inflight = std_tag_id_t'(m_inflight_q.size());
  if (cur_inflight > m_peak_inflight) begin
    m_peak_inflight = cur_inflight;
  end
  return 1'b1;
endfunction : issue

// Matches completion to oldest active tag entry and checks retirement order.
function bit std_rob_tracker::complete(
  input  std_tag_id_t     tag,
  input  RSP_T            rsp,
  input  longint unsigned cycle,
  output REQ_T            matched_req,
  output longint unsigned latency
);
  REQ_T       empty_req;
  rob_entry_t ent;
  int         idx;
  bit         ok;

  matched_req = empty_req;
  latency     = 64'd0;
  m_last_rsp  = rsp;
  ok          = 1'b1;

  idx = m_find_oldest_idx(tag);
  if (idx < 0) begin
    m_report_err("STD_TAG_PHANTOM",
      $sformatf("[%s] Phantom completion on idle tag=%0d at cycle %0d",
        get_name(), tag, cycle));
    return 1'b0;
  end

  if ((m_order_mode == STD_TAG_IN_ORDER) && (idx > 0)) begin
    m_report_err("STD_TAG_ORDER",
      $sformatf("[%s] Out-of-order completion on tag=%0d at cycle %0d ahead of older tag=%0d (cycle %0d)",
        get_name(), tag, cycle, m_inflight_q[0].tag, m_inflight_q[0].issue_cycle));
    ok = 1'b0;
  end

  ent         = m_inflight_q[idx];
  matched_req = ent.req;
  latency     = (cycle >= ent.issue_cycle) ? (cycle - ent.issue_cycle) : 64'd0;
  m_inflight_q.delete(idx);

  m_completed_cnt++;
  m_total_latency += latency;
  if (latency > m_max_latency) begin
    m_max_latency = latency;
  end
  return ok;
endfunction : complete

// Sweeps active entries for age violations exceeding max_age_cycles.
function bit std_rob_tracker::check_timeouts(
  longint unsigned cur_cycle,
  longint unsigned max_age_cycles
);
  bit ok;
  ok = 1'b1;
  foreach (m_inflight_q[i]) begin
    if (cur_cycle > m_inflight_q[i].issue_cycle) begin
      longint unsigned age;
      age = cur_cycle - m_inflight_q[i].issue_cycle;
      if (age > max_age_cycles) begin
        ok = 1'b0;
        if (!m_inflight_q[i].timeout_reported) begin
          m_inflight_q[i].timeout_reported = 1'b1;
          m_report_err("STD_TAG_TIMEOUT",
            $sformatf("[%s] Tag=%0d stalled for %0d cycles (> max=%0d, issued=%0d, cur=%0d)",
              get_name(), m_inflight_q[i].tag, age, max_age_cycles,
              m_inflight_q[i].issue_cycle, cur_cycle));
        end
      end
    end
  end
  return ok;
endfunction : check_timeouts

// Verifies zero unretired entries remain at end of test.
function bit std_rob_tracker::check_quiescent();
  if (m_inflight_q.size() == 0) begin
    return 1'b1;
  end
  m_report_err("STD_TAG_LEAK",
    $sformatf("[%s] EOT tag leak: %0d unretired entries (oldest tag=%0d issued at cycle %0d)",
      get_name(), m_inflight_q.size(), m_inflight_q[0].tag,
      m_inflight_q[0].issue_cycle));
  return 1'b0;
endfunction : check_quiescent

// Clears active queue on protocol reset.
function void std_rob_tracker::reset();
  m_inflight_q.delete();
endfunction : reset

// Returns current in-flight entry count.
function int unsigned std_rob_tracker::in_flight_count();
  return std_tag_id_t'(m_inflight_q.size());
endfunction : in_flight_count

// Returns cumulative retired transaction count.
function longint unsigned std_rob_tracker::completed_count();
  return m_completed_cnt;
endfunction : completed_count

// Returns peak completion latency in cycles.
function longint unsigned std_rob_tracker::max_latency();
  return m_max_latency;
endfunction : max_latency

// Returns cumulative error count.
function int unsigned std_rob_tracker::error_count();
  return m_error_cnt;
endfunction : error_count

// Returns most recently completed response payload.
function std_rob_tracker::rsp_t std_rob_tracker::last_rsp();
  return m_last_rsp;
endfunction : last_rsp

// Emits UVM diagnostic summary of ROB counts and latencies.
function void std_rob_tracker::report(uvm_verbosity verbosity = UVM_LOW);
  longint unsigned avg_lat;
  if (uvm_report_enabled(verbosity, UVM_INFO, "STD_TAG") == 0) begin
    return;
  end
  avg_lat = (m_completed_cnt > 64'd0) ? (m_total_latency / m_completed_cnt) : 64'd0;
  uvm_report_info("STD_TAG",
    $sformatf(
      "[%s] ROB Summary | completed=%0d in_flight=%0d peak_inflight=%0d avg_lat=%0d max_lat=%0d errors=%0d",
      get_name(), m_completed_cnt, m_inflight_q.size(), m_peak_inflight,
      avg_lat, m_max_latency, m_error_cnt),
    verbosity, `__FILE__, `__LINE__);
endfunction : report

`endif // STD_ROB_TRACKER_SVH
