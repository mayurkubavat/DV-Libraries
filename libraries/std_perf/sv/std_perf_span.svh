//------------------------------------------------------------------------------
// CLASS: std_perf_span
//
// Keyed begin/end latency, concurrency, reorder, and Little's Law tracker.
//
// Example:
//| std_perf_span rd_lat = new("soc.axi.rd.lat");
//| rd_lat.begin_span(arid, cyc);
//| longint d = rd_lat.end_span(rid, cyc);
//
// CONTRACT:
//   * [span.fifo] Spans sharing a ~key~ close in FIFO order; distinct keys
//     complete in arbitrary order.
//   * [span.reorder] Completing before an older span increments ~"reorders"~.
//   * [span.unmatched] <end_span> with no open span for ~key~ increments
//     ~"unmatched"~ and returns ~-1~.
//   * [span.sampled] ~outstanding~, ~outstanding_max~, ~aborted~, and ~begins~
//     reflect real transaction counts scaled by sampling weight.
//   * [span.cancel] <cancel> and <abort_all> discard open spans without
//     recording latency and count them in ~"aborted"~.
//   * [span.little] ~"littles_ratio"~ equals ~outstanding_mean / (throughput * mean)~.
//------------------------------------------------------------------------------
`ifndef STD_PERF_SPAN_SVH
`define STD_PERF_SPAN_SVH

// Keyed transaction span metric handle.
class std_perf_span extends std_perf_metric;

  protected std_perf_span m_by[string];

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Create a span metric named ~name~ (~wrap~ is reserved for child handles).
  //----------------------------------------------------------------------------
  extern function new(string name, chandle wrap = null);

  //----------------------------------------------------------------------------
  // Function: by
  //
  // Return or create the labelled child span for ~labels~ (isolated key space).
  //----------------------------------------------------------------------------
  extern function std_perf_span by(string labels);

  //----------------------------------------------------------------------------
  // Function: begin_span
  //
  // Open a span for ~key~ at timestamp ~at~ (~-1~ = now).
  //----------------------------------------------------------------------------
  function void begin_span(longint key, longint at = -1);
    if (std_perf_span_begin(m_h, key, std_perf_time::resolve(at)) != 0) begin
      std_perf_msg::error("STD_PERF", dv_dpi_last_error());
    end
  endfunction : begin_span

  //----------------------------------------------------------------------------
  // Function: end_span
  //
  // Close oldest open span for ~key~ at ~at~, returning latency or ~-1~.
  //----------------------------------------------------------------------------
  function longint end_span(longint key, longint at = -1);
    return std_perf_span_end(m_h, key, std_perf_time::resolve(at));
  endfunction : end_span

  //----------------------------------------------------------------------------
  // Function: cancel
  //
  // Drop oldest open span for ~key~ without latency (~1~ if dropped, else ~0~).
  //----------------------------------------------------------------------------
  function bit cancel(longint key, longint at = -1);
    return std_perf_span_cancel(m_h, key, std_perf_time::resolve(at)) == 0;
  endfunction : cancel

  //----------------------------------------------------------------------------
  // Function: abort_all
  //
  // Drop all open spans at ~at~ (mid-test reset), returning raw count dropped.
  //----------------------------------------------------------------------------
  function longint abort_all(longint at = -1);
    return std_perf_span_abort_all(m_h, std_perf_time::resolve(at));
  endfunction : abort_all

  //----------------------------------------------------------------------------
  // Function: outstanding
  //
  // Return number of currently open spans (scaled by sampling weight).
  //----------------------------------------------------------------------------
  function longint outstanding();
    return std_perf_span_outstanding(m_h);
  endfunction : outstanding

  //----------------------------------------------------------------------------
  // Function: open_for
  //
  // Return number of currently open spans for ~key~.
  //----------------------------------------------------------------------------
  function longint open_for(longint key);
    return std_perf_span_open_for(m_h, key);
  endfunction : open_for

  //----------------------------------------------------------------------------
  // Function: oldest_age
  //
  // Return age in ticks of oldest open span at ~at~, or ~-1~ when none open.
  //----------------------------------------------------------------------------
  function longint oldest_age(longint at = -1);
    return std_perf_span_oldest_age(m_h, std_perf_time::resolve(at));
  endfunction : oldest_age

  //----------------------------------------------------------------------------
  // Function: percentile
  //
  // Return latency percentile ~p~ (~0.0..100.0~).
  //----------------------------------------------------------------------------
  function real percentile(real p);
    return stat($sformatf("p%0g", p));
  endfunction : percentile

endclass : std_perf_span

// Implementation of std_perf_span::new.
function std_perf_span::new(string name, chandle wrap = null);
  super.new();
  if (wrap != null) begin
    adopt(wrap);
  end else begin
    bind_handle(name, std_perf_span_new(name));
  end
endfunction : new

// Implementation of std_perf_span::by.
function std_perf_span std_perf_span::by(string labels);
  if (!m_by.exists(labels)) begin
    chandle c = child_h(labels);
    if (c == null) begin
      return this;
    end
    m_by[labels] = new("", c);
  end
  return m_by[labels];
endfunction : by

`endif // STD_PERF_SPAN_SVH
