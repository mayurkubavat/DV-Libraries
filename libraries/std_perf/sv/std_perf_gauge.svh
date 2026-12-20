//------------------------------------------------------------------------------
// CLASS: std_perf_gauge
//
// Time-weighted occupancy / queue-depth / buffer-level gauge metric.
//
// Example:
//| std_perf_gauge mshr = new("soc.l2.mshr_occ");
//| mshr.inc(1, cyc);
//| mshr.dec(1, cyc + 12);
//
// CONTRACT:
//   * [gauge.weight] <set> weights the previous level by elapsed ticks since
//     the prior event; all distribution stats are time-weighted.
//   * [gauge.inc] <inc> and <dec> adjust the instantaneous level by ~delta~.
//   * [gauge.labels] Child gauge deltas sum into the parent gauge's level.
//   * [gauge.frac] ~"frac_ge.N"~, ~"frac_le.N"~, and ~"frac_at.N"~ report the
//     fraction of observed ticks spent matching level ~N~.
//   * [gauge.sync] <sync> integrates the current level up to timestamp ~at~.
//------------------------------------------------------------------------------
`ifndef STD_PERF_GAUGE_SVH
`define STD_PERF_GAUGE_SVH

// Time-weighted occupancy gauge metric handle.
class std_perf_gauge extends std_perf_metric;

  protected std_perf_gauge m_by[string];

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Create a gauge metric named ~name~ initialized at level ~0~.
  //----------------------------------------------------------------------------
  extern function new(string name, chandle wrap = null);

  //----------------------------------------------------------------------------
  // Function: by
  //
  // Return or create the labelled child gauge for ~labels~.
  //----------------------------------------------------------------------------
  extern function std_perf_gauge by(string labels);

  //----------------------------------------------------------------------------
  // Function: set
  //
  // Set gauge level to ~level~ starting at ~at~ (~-1~ = now).
  //----------------------------------------------------------------------------
  function void set(longint level, longint at = -1);
    std_perf_gauge_set(m_h, std_perf_time::resolve(at), level);
  endfunction : set

  //----------------------------------------------------------------------------
  // Function: inc
  //
  // Add ~delta~ to the current gauge level at ~at~.
  //----------------------------------------------------------------------------
  function void inc(longint delta = 1, longint at = -1);
    std_perf_gauge_inc(m_h, std_perf_time::resolve(at), delta);
  endfunction : inc

  //----------------------------------------------------------------------------
  // Function: dec
  //
  // Subtract ~delta~ from the current gauge level at ~at~.
  //----------------------------------------------------------------------------
  function void dec(longint delta = 1, longint at = -1);
    std_perf_gauge_inc(m_h, std_perf_time::resolve(at), -delta);
  endfunction : dec

  //----------------------------------------------------------------------------
  // Function: sync
  //
  // Extend integration of the current level up to timestamp ~at~.
  //----------------------------------------------------------------------------
  function void sync(longint at = -1);
    set(level(), at);
  endfunction : sync

  //----------------------------------------------------------------------------
  // Function: level
  //
  // Return the current instantaneous gauge level.
  //----------------------------------------------------------------------------
  function longint level();
    return std_perf_gauge_level(m_h);
  endfunction : level

  //----------------------------------------------------------------------------
  // Function: frac_at_least
  //
  // Return fraction of integrated ticks spent at level ~>= n~.
  //----------------------------------------------------------------------------
  function real frac_at_least(longint n);
    return stat($sformatf("frac_ge.%0d", n));
  endfunction : frac_at_least

endclass : std_perf_gauge

// Implementation of std_perf_gauge::new.
function std_perf_gauge::new(string name, chandle wrap = null);
  super.new();
  if (wrap != null) begin
    adopt(wrap);
  end else begin
    bind_handle(name, std_perf_gauge_new(name));
  end
endfunction : new

// Implementation of std_perf_gauge::by.
function std_perf_gauge std_perf_gauge::by(string labels);
  if (!m_by.exists(labels)) begin
    chandle c = child_h(labels);
    if (c == null) begin
      return this;
    end
    m_by[labels] = new("", c);
  end
  return m_by[labels];
endfunction : by

`endif // STD_PERF_GAUGE_SVH
