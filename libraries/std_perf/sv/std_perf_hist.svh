//------------------------------------------------------------------------------
// CLASS: std_perf_hist
//
// HDR-style log-linear histogram metric for latencies, burst sizes, and gaps.
//
// Example:
//| std_perf_hist burst_len = new("soc.dma.rd.burst");
//| burst_len.record(16);
//| real p99 = burst_len.percentile(99.0);
//
// CONTRACT:
//   * [hist.neg] Values below ~0~ are clamped to ~0~.
//   * [hist.pct] ~pNN~ is nearest-rank percentile; ~"p999"~ is 99.9th.
//   * [hist.exact] Exact below ~2^bits~ (128 at default ~bits=7~) and bounded
//     within ~2^(1-bits)~ relative bucket width above; ~count~, ~mean~, ~min~,
//     and ~max~ are exact.
//   * [hist.std] ~std~ returns population standard deviation.
//------------------------------------------------------------------------------
`ifndef STD_PERF_HIST_SVH
`define STD_PERF_HIST_SVH

// HDR-style log-linear histogram metric handle.
class std_perf_hist extends std_perf_metric;

  protected std_perf_hist m_by[string];

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Create a histogram named ~name~ (~wrap~ is reserved for labelled children).
  //----------------------------------------------------------------------------
  extern function new(string name, chandle wrap = null);

  //----------------------------------------------------------------------------
  // Function: by
  //
  // Return or create the labelled child histogram for ~labels~ (~"k=v[,k=v]"~).
  //----------------------------------------------------------------------------
  extern function std_perf_hist by(string labels);

  //----------------------------------------------------------------------------
  // Function: record
  //
  // Record one observation ~v~ (~v < 0~ counts as ~0~).
  //----------------------------------------------------------------------------
  function void record(longint v);
    std_perf_hist_rec(m_h, v);
  endfunction : record

  //----------------------------------------------------------------------------
  // Function: record_n
  //
  // Record observation ~v~ with multiplicity ~n~ (~n <= 0~ is ignored).
  //----------------------------------------------------------------------------
  function void record_n(longint v, longint n);
    std_perf_hist_rec_n(m_h, v, n);
  endfunction : record_n

  //----------------------------------------------------------------------------
  // Function: merge
  //
  // Add all samples from ~other~ into this histogram.
  //----------------------------------------------------------------------------
  function void merge(std_perf_metric other);
    if (std_perf_hist_merge(m_h, other.handle()) != 0) begin
      std_perf_msg::error("STD_PERF", dv_dpi_last_error());
    end
  endfunction : merge

  //----------------------------------------------------------------------------
  // Function: mean
  //
  // Return exact arithmetic mean of recorded samples (~0~ when empty).
  //----------------------------------------------------------------------------
  function real mean();
    return stat("mean");
  endfunction : mean

  //----------------------------------------------------------------------------
  // Function: percentile
  //
  // Return nearest-rank percentile ~p~ (~0.0..100.0~).
  //----------------------------------------------------------------------------
  function real percentile(real p);
    return stat($sformatf("p%0g", p));
  endfunction : percentile

  //----------------------------------------------------------------------------
  // Function: count
  //
  // Return total sample count.
  //----------------------------------------------------------------------------
  function longint count();
    return longint'(stat("count"));
  endfunction : count

endclass : std_perf_hist

// Implementation of std_perf_hist::new.
function std_perf_hist::new(string name, chandle wrap = null);
  super.new();
  if (wrap != null) begin
    adopt(wrap);
  end else begin
    bind_handle(name, std_perf_hist_new(name));
  end
endfunction : new

// Implementation of std_perf_hist::by.
function std_perf_hist std_perf_hist::by(string labels);
  if (!m_by.exists(labels)) begin
    chandle c = child_h(labels);
    if (c == null) begin
      return this;
    end
    m_by[labels] = new("", c);
  end
  return m_by[labels];
endfunction : by

`endif // STD_PERF_HIST_SVH
