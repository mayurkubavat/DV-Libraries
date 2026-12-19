//------------------------------------------------------------------------------
// CLASS: std_perf_snapshot
//
// Point-in-time additive snapshot of all registered metrics for computing
// interval deltas via <delta> and <delta_to>.
//
// CONTRACT:
//   * [region.flush] Constructing a snapshot flushes all probes first.
//   * [region.passive] Taking a snapshot does not advance rate windows or span
//     measured time; gauges extend their current level up to ~at~.
//------------------------------------------------------------------------------
`ifndef STD_PERF_SNAPSHOT_SVH
`define STD_PERF_SNAPSHOT_SVH

// Point-in-time additive snapshot handle.
class std_perf_snapshot;

  protected chandle m_h = null;
  protected longint m_t = 0;

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Capture a snapshot of all registered metrics at timestamp ~at~ (~-1~ = now).
  //----------------------------------------------------------------------------
  extern function new(longint at = -1);

  //----------------------------------------------------------------------------
  // Function: time_of
  //
  // Return tick timestamp when this snapshot was captured.
  //----------------------------------------------------------------------------
  function longint time_of();
    return m_t;
  endfunction : time_of

  //----------------------------------------------------------------------------
  // Function: handle
  //
  // Return underlying C snapshot ~chandle~.
  //----------------------------------------------------------------------------
  function chandle handle();
    return m_h;
  endfunction : handle

  //----------------------------------------------------------------------------
  // Function: delta_to
  //
  // Compute interval statistic ~stat~ of ~metric~ from this snapshot to ~later~.
  //----------------------------------------------------------------------------
  extern function real delta_to(std_perf_snapshot later, string metric, string stat);

  //----------------------------------------------------------------------------
  // Function: delta
  //
  // Compute interval statistic ~stat~ of ~metric~ from this snapshot to ~at~.
  //----------------------------------------------------------------------------
  extern function real delta(string metric, string stat, longint at = -1);

  //----------------------------------------------------------------------------
  // Function: free
  //
  // Release C snapshot memory early.
  //----------------------------------------------------------------------------
  extern function void free();

  //----------------------------------------------------------------------------
  // Function: take_ownership
  //
  // Transfer C snapshot handle ownership to a <std_perf_region>.
  //----------------------------------------------------------------------------
  function chandle take_ownership();
    chandle h = m_h;
    m_h = null;
    return h;
  endfunction : take_ownership

endclass : std_perf_snapshot

// Implementation of std_perf_snapshot::new.
function std_perf_snapshot::new(longint at = -1);
  std_perf_registry::flush_all();
  m_t = std_perf_time::resolve(at);
  m_h = std_perf_snap_take(m_t);
  if (m_h == null) begin
    std_perf_msg::error("STD_PERF_SNAP", dv_dpi_last_error());
  end
endfunction : new

// Implementation of std_perf_snapshot::free.
function void std_perf_snapshot::free();
  if (m_h != null) begin
    std_perf_snap_free(m_h);
  end
  m_h = null;
endfunction : free

// Implementation of std_perf_snapshot::delta_to.
function real std_perf_snapshot::delta_to(std_perf_snapshot later, string metric, string stat);
  real v;
  if (std_perf_snap_delta(m_h, later.handle(), metric, stat, v) != 0) begin
    std_perf_msg::error("STD_PERF_SNAP", dv_dpi_last_error());
  end
  return v;
endfunction : delta_to

// Implementation of std_perf_snapshot::delta.
function real std_perf_snapshot::delta(string metric, string stat, longint at = -1);
  std_perf_snapshot now_s = new(at);
  real v = delta_to(now_s, metric, stat);
  now_s.free();
  return v;
endfunction : delta

`endif // STD_PERF_SNAPSHOT_SVH
