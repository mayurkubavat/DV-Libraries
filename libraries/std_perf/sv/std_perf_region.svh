//------------------------------------------------------------------------------
// CLASS: std_perf_region
//
// Named simulation interval ~[t0, t1)~ (e.g. ~"boot"~, ~"steady"~, ~"drain"~)
// recorded into text and JSON reports and queryable via <get>.
//
// CONTRACT:
//   * [region.stats] Supports additive interval stats (~count~, ~mean~, ~pNN~,
//     ~total~, ~per_tick~, ~throughput~, ~outstanding_mean~, ~littles_ratio~).
//   * [region.created] Metrics created inside an active region count from zero.
//   * [region.finish] Any region left open at <std_perf::finish> is closed with
//     a warning.
//   * [region.close] Closing a region twice reports an error and preserves the
//     original interval.
//------------------------------------------------------------------------------
`ifndef STD_PERF_REGION_SVH
`define STD_PERF_REGION_SVH

// Named measurement region scope.
class std_perf_region;

  protected static std_perf_region m_open[$] = '{};

  protected string            m_name   = "";
  protected std_perf_snapshot m_start  = null;
  protected bit               m_closed = 1'b0;
  protected longint           m_t0     = 0;
  protected longint           m_t1     = 0;
  protected int               m_idx    = -1;

  //----------------------------------------------------------------------------
  // Function: n_open
  //
  // Return count of currently open regions.
  //----------------------------------------------------------------------------
  static function int n_open();
    return m_open.size();
  endfunction : n_open

  //----------------------------------------------------------------------------
  // Function: close_all_open
  //
  // Close every open region with a warning (called by <std_perf::finish>).
  //----------------------------------------------------------------------------
  extern static function void close_all_open();

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Open region ~name~ starting at timestamp ~at~ (~-1~ = now).
  //----------------------------------------------------------------------------
  extern function new(string name, longint at = -1);

  //----------------------------------------------------------------------------
  // Function: name
  //
  // Return region name.
  //----------------------------------------------------------------------------
  function string name();
    return m_name;
  endfunction : name

  //----------------------------------------------------------------------------
  // Function: is_closed
  //
  // Return ~1~ if <close> has completed on this region.
  //----------------------------------------------------------------------------
  function bit is_closed();
    return m_closed;
  endfunction : is_closed

  //----------------------------------------------------------------------------
  // Function: t0
  //
  // Return start tick of this region.
  //----------------------------------------------------------------------------
  function longint t0();
    return m_t0;
  endfunction : t0

  //----------------------------------------------------------------------------
  // Function: t1
  //
  // Return end tick of this region (~0~ while still open).
  //----------------------------------------------------------------------------
  function longint t1();
    return m_t1;
  endfunction : t1

  //----------------------------------------------------------------------------
  // Function: close
  //
  // Close this region at ~at~ (~-1~ = now) and register it in C.
  //----------------------------------------------------------------------------
  extern function void close(longint at = -1);

  //----------------------------------------------------------------------------
  // Function: get
  //
  // Read interval statistic ~stat~ of ~metric~ within this region.
  //----------------------------------------------------------------------------
  extern function real get(string metric, string stat);

endclass : std_perf_region

// Implementation of std_perf_region::new.
function std_perf_region::new(string name, longint at = -1);
  m_name = name;
  m_start = new(at);
  m_t0 = m_start.time_of();
  m_open.push_back(this);
endfunction : new

// Implementation of std_perf_region::close_all_open.
function void std_perf_region::close_all_open();
  while (m_open.size() > 0) begin
    std_perf_region r = m_open[0];
    std_perf_msg::warn("STD_PERF_REGION", {"region '", r.name(), "' still open at finish; closed there"});
    r.close();
  end
endfunction : close_all_open

// Implementation of std_perf_region::close.
function void std_perf_region::close(longint at = -1);
  std_perf_snapshot fin;
  if (m_closed) begin
    std_perf_msg::error("STD_PERF_REGION", {"region '", m_name, "' closed twice"});
    return;
  end
  fin = new(at);
  m_t1 = fin.time_of();
  m_idx = std_perf_region_count();
  if (std_perf_region_add(m_name, m_start.take_ownership(), fin.take_ownership()) != 0) begin
    std_perf_msg::error("STD_PERF_REGION", dv_dpi_last_error());
  end
  m_closed = 1'b1;
  foreach (m_open[i]) begin
    std_perf_region r_cur = m_open[i];
    if (r_cur == this) begin
      m_open.delete(i);
      break;
    end
  end
endfunction : close

// Implementation of std_perf_region::get.
function real std_perf_region::get(string metric, string stat);
  real v;
  if (!m_closed) begin
    return m_start.delta(metric, stat);
  end
  if (std_perf_region_stat_i(m_idx, metric, stat, v) != 0) begin
    std_perf_msg::error("STD_PERF_REGION", dv_dpi_last_error());
  end
  return v;
endfunction : get

`endif // STD_PERF_REGION_SVH
