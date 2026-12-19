//------------------------------------------------------------------------------
// CLASS: std_perf_rate
//
// Tumbling-window throughput and link-efficiency tracker.
//
// Example:
//| std_perf_rate bw = new("soc.noc.bytes", 1000, 1'b1);
//| bw.set_capacity(32.0);
//| bw.add(64.0, cyc);
//
// CONTRACT:
//   * [rate.window] Windows cover ~[k*window, (k+1)*window)~ starting at the
//     first <add> (or <mark_start>). Idle windows record ~0~ so ~per_tick~,
//     ~mean~, and ~min~ reflect idle periods.
//   * [rate.finalize] <std_perf::report> finalizes partial trailing windows
//     into ~total~ and ~per_tick~ without distorting ~peak~ or ~min~.
//   * [rate.capacity] Setting ~capacity > 0~ enables ~"efficiency"~ and
//     ~"peak_efficiency"~.
//------------------------------------------------------------------------------
`ifndef STD_PERF_RATE_SVH
`define STD_PERF_RATE_SVH

// Tumbling-window rate metric handle.
class std_perf_rate extends std_perf_metric;

  protected std_perf_rate m_by[string];
  longint                 window = 100;

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Create a rate metric over ~window~ ticks; set ~keep_series=1~ to retain
  // per-window values for <series> and HTML time-series plots.
  //----------------------------------------------------------------------------
  extern function new(string name, longint window = 100, bit keep_series = 0, chandle wrap = null);

  //----------------------------------------------------------------------------
  // Function: by
  //
  // Return or create the labelled child rate for ~labels~.
  //----------------------------------------------------------------------------
  extern function std_perf_rate by(string labels);

  //----------------------------------------------------------------------------
  // Function: add
  //
  // Record ~amount~ at timestamp ~at~ (~-1~ = now).
  //----------------------------------------------------------------------------
  function void add(real amount, longint at = -1);
    std_perf_rate_add(m_h, std_perf_time::resolve(at), amount);
  endfunction : add

  //----------------------------------------------------------------------------
  // Function: mark_start
  //
  // Open tumbling windows at ~at~ with zero amount so leading idle ticks count.
  //----------------------------------------------------------------------------
  function void mark_start(longint at = -1);
    add(0.0, at);
  endfunction : mark_start

  //----------------------------------------------------------------------------
  // Function: set_capacity
  //
  // Configure theoretical peak ~per_tick~ capacity (> 0) for efficiency stats.
  //----------------------------------------------------------------------------
  function void set_capacity(real per_tick);
    if (std_perf_rate_set_capacity(m_h, per_tick) != 0) begin
      std_perf_msg::error("STD_PERF", dv_dpi_last_error());
    end
  endfunction : set_capacity

  //----------------------------------------------------------------------------
  // Function: per_tick
  //
  // Return average amount per tick across elapsed windows.
  //----------------------------------------------------------------------------
  function real per_tick();
    return stat("per_tick");
  endfunction : per_tick

  //----------------------------------------------------------------------------
  // Function: total
  //
  // Return cumulative amount recorded.
  //----------------------------------------------------------------------------
  function real total();
    return stat("total");
  endfunction : total

  //----------------------------------------------------------------------------
  // Function: efficiency
  //
  // Return ~per_tick / capacity~ (reports error if capacity was not set).
  //----------------------------------------------------------------------------
  function real efficiency();
    return stat("efficiency");
  endfunction : efficiency

  //----------------------------------------------------------------------------
  // Function: series
  //
  // Return recorded amount for closed window ~idx~ (requires ~keep_series=1~).
  //----------------------------------------------------------------------------
  function real series(int idx);
    real v = 0.0;
    void'(std_perf_rate_series(m_h, idx, v));
    return v;
  endfunction : series

endclass : std_perf_rate

// Implementation of std_perf_rate::new.
function std_perf_rate::new(string name, longint window = 100, bit keep_series = 0, chandle wrap = null);
  super.new();
  this.window = window;
  if (wrap != null) begin
    adopt(wrap);
  end else begin
    bind_handle(name, std_perf_rate_new(name, window, int'(keep_series)));
  end
endfunction : new

// Implementation of std_perf_rate::by.
function std_perf_rate std_perf_rate::by(string labels);
  if (!m_by.exists(labels)) begin
    chandle c = child_h(labels);
    if (c == null) begin
      return this;
    end
    m_by[labels] = new("", window, 1'b0, c);
  end
  return m_by[labels];
endfunction : by

`endif // STD_PERF_RATE_SVH
