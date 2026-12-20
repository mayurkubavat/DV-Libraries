//------------------------------------------------------------------------------
// CLASS: std_perf_bw
//
// Link bandwidth, efficiency vs. peak capacity, protocol goodput, and retry
// overhead tracker.
//
// CONTRACT:
//   * [bw.add] <add> requires ~wire_b >= payload~ (defaults ~wire_b = payload~).
//   * [bw.retry] <retry> adds to wire and retry rates without adding payload.
//   * [bw.efficiency] <efficiency> returns ~payload.per_tick / capacity~ and
//     reports an error if ~capacity <= 0~.
//   * [bw.labels] <by> creates per-label-set link views that aggregate into the
//     base link metrics.
//------------------------------------------------------------------------------
`ifndef STD_PERF_BW_SVH
`define STD_PERF_BW_SVH

// Link bandwidth, goodput, and efficiency measurement class.
class std_perf_bw;

  protected string      m_name        = "";
  protected real        m_cap         = 0.0;
  std_perf_rate         payload_rate  = null;
  std_perf_rate         wire_rate     = null;
  std_perf_rate         retry_rate    = null;
  std_perf_ratio        goodput_ratio = null;
  std_perf_ratio        retry_ratio   = null;
  protected std_perf_bw m_base        = null;
  protected std_perf_bw m_by[string];

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Construct link bandwidth tracker ~name~ over ~window~ ticks with optional
  // ~capacity~ (bytes per tick) and optional ~keep_series~.
  //----------------------------------------------------------------------------
  extern function new(string name, longint window = 1000, real capacity = 0.0, std_perf_bw base = null,
                      string suffix = "", string labels = "", bit keep_series = 0);

  //----------------------------------------------------------------------------
  // Function: by
  //
  // Return or create labelled link view for ~labels~ (~"vc=0,op=rd"~).
  //----------------------------------------------------------------------------
  extern function std_perf_bw by(string labels);

  //----------------------------------------------------------------------------
  // Function: is_child
  //
  // Return ~1~ on a labelled child view created by <by>.
  //----------------------------------------------------------------------------
  function bit is_child();
    return m_base != null;
  endfunction : is_child

  //----------------------------------------------------------------------------
  // Function: mark_start
  //
  // Open payload, wire, and retry windows at ~at~ so leading idle ticks count.
  //----------------------------------------------------------------------------
  extern function void mark_start(longint at = -1);

  //----------------------------------------------------------------------------
  // Function: add
  //
  // Record ~payload~ bytes carried in ~wire_b~ wire bytes at ~at~.
  //----------------------------------------------------------------------------
  extern function void add(longint payload, longint wire_b = -1, longint at = -1);

  //----------------------------------------------------------------------------
  // Function: retry
  //
  // Record ~wire_bytes~ resent on the wire at ~at~ (no payload credit).
  //----------------------------------------------------------------------------
  extern function void retry(longint wire_bytes, longint at = -1);

  //----------------------------------------------------------------------------
  // Function: name
  //
  // Return link tracker name.
  //----------------------------------------------------------------------------
  function string name();
    return m_name;
  endfunction : name

  //----------------------------------------------------------------------------
  // Function: per_tick
  //
  // Return payload bytes per tick.
  //----------------------------------------------------------------------------
  function real per_tick();
    return payload_rate.per_tick();
  endfunction : per_tick

  //----------------------------------------------------------------------------
  // Function: goodput
  //
  // Return ~payload.total / wire.total~.
  //----------------------------------------------------------------------------
  function real goodput();
    return goodput_ratio.value();
  endfunction : goodput

  //----------------------------------------------------------------------------
  // Function: retry_frac
  //
  // Return ~retry.total / wire.total~.
  //----------------------------------------------------------------------------
  function real retry_frac();
    return retry_ratio.value();
  endfunction : retry_frac

  //----------------------------------------------------------------------------
  // Function: efficiency
  //
  // Return ~payload.per_tick / capacity~ (reports error when ~capacity <= 0~).
  //----------------------------------------------------------------------------
  extern function real efficiency();

endclass : std_perf_bw

// Implementation of std_perf_bw::new.
function std_perf_bw::new(string name, longint window = 1000, real capacity = 0.0, std_perf_bw base = null,
                          string suffix = "", string labels = "", bit keep_series = 0);
  m_name = {name, suffix};
  m_cap = capacity;
  m_base = base;
  if (base == null) begin
    payload_rate = new({name, ".payload"}, window, keep_series);
    wire_rate    = new({name, ".wire"}, window, keep_series);
    retry_rate   = new({name, ".retry"}, window, keep_series);
  end else begin
    payload_rate = base.payload_rate.by(labels);
    wire_rate    = base.wire_rate.by(labels);
    retry_rate   = base.retry_rate.by(labels);
  end
  goodput_ratio = new({name, ".goodput", suffix}, {name, ".payload", suffix}, "total", {name, ".wire", suffix},
                      "total");
  retry_ratio   = new({name, ".retry_frac", suffix}, {name, ".retry", suffix}, "total", {name, ".wire", suffix},
                      "total");
  if (capacity > 0.0 && base == null) begin
    payload_rate.set_capacity(capacity);
    wire_rate.set_capacity(capacity);
  end
endfunction : new

// Implementation of std_perf_bw::by.
function std_perf_bw std_perf_bw::by(string labels);
  std_perf_rate p;
  string base_n;
  string suffix;
  if (m_base != null) begin
    std_perf_msg::error("STD_PERF_BW", {m_name, ": already a labelled child; label the base"});
    return this;
  end
  p = payload_rate.by(labels);
  if (p == payload_rate) begin
    return this;
  end
  base_n = payload_rate.name();
  suffix = p.name().substr(base_n.len(), p.name().len() - 1);
  if (!m_by.exists(suffix)) begin
    m_by[suffix] = new(m_name, payload_rate.window, m_cap, this, suffix, labels);
  end
  return m_by[suffix];
endfunction : by

// Implementation of std_perf_bw::mark_start.
function void std_perf_bw::mark_start(longint at = -1);
  longint t = std_perf_time::resolve(at);
  payload_rate.mark_start(t);
  wire_rate.mark_start(t);
  retry_rate.mark_start(t);
endfunction : mark_start

// Implementation of std_perf_bw::add.
function void std_perf_bw::add(longint payload, longint wire_b = -1, longint at = -1);
  longint t = std_perf_time::resolve(at);
  longint wb = (wire_b < 0) ? payload : wire_b;
  if (wb < payload) begin
    std_perf_msg::error("STD_PERF_BW", $sformatf("%s: wire bytes %0d < payload bytes %0d", m_name, wb, payload));
    wb = payload;
  end
  payload_rate.add(real'(payload), t);
  wire_rate.add(real'(wb), t);
  retry_rate.add(0.0, t);
endfunction : add

// Implementation of std_perf_bw::retry.
function void std_perf_bw::retry(longint wire_bytes, longint at = -1);
  longint t = std_perf_time::resolve(at);
  payload_rate.add(0.0, t);
  wire_rate.add(real'(wire_bytes), t);
  retry_rate.add(real'(wire_bytes), t);
endfunction : retry

// Implementation of std_perf_bw::efficiency.
function real std_perf_bw::efficiency();
  if (m_cap <= 0.0) begin
    std_perf_msg::error("STD_PERF_BW", {m_name, ": efficiency needs a capacity"});
    return 0.0;
  end
  return payload_rate.efficiency();
endfunction : efficiency

`endif // STD_PERF_BW_SVH
