//------------------------------------------------------------------------------
// CLASS: std_perf_credit_pool
//
// Finite credit / buffer / MSHR / tag resource tracker measuring occupancy,
// exhaustion fraction, denials, and protocol bugs (over-take, double-give,
// end-of-test leaks).
//
// CONTRACT:
//   * [credit.take] <take> reports an error and takes nothing if fewer than ~n~
//     units are free.
//   * [credit.try] <try_take> takes ~n~ units and returns ~1~ when available,
//     else increments ~N.denied~ and returns ~0~.
//   * [credit.give] <give> verifies this holder owns at least ~n~ units;
//     returning another holder's or unheld units is an error.
//   * [credit.leak] <final_check> reports an error naming every holder with
//     unreturned units unless <allow_held_at_end> was set.
//------------------------------------------------------------------------------
`ifndef STD_PERF_CREDIT_POOL_SVH
`define STD_PERF_CREDIT_POOL_SVH

// Credit pool occupancy, denial, and protocol leak verifier.
class std_perf_credit_pool extends std_perf_checker;

  protected string               m_name       = "";
  protected int                  m_size       = 0;
  protected int                  m_held       = 0;
  protected int                  m_own        = 0;
  protected bit                  m_allow_held = 1'b0;
  protected std_perf_credit_pool m_base       = null;
  protected std_perf_credit_pool m_by[string];
  std_perf_gauge                 in_use_g     = null;
  std_perf_counter               denied_c     = null;

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Create a pool named ~name~ of capacity ~size~ units.
  //----------------------------------------------------------------------------
  extern function new(string name, int size, std_perf_credit_pool base = null, string suffix = "",
                      string labels = "");

  //----------------------------------------------------------------------------
  // Function: by
  //
  // Return or create per-requester holder ~labels~ sharing this pool.
  //----------------------------------------------------------------------------
  extern function std_perf_credit_pool by(string labels);

  //----------------------------------------------------------------------------
  // Function: is_child
  //
  // Return ~1~ if this object is a labelled holder created by <by>.
  //----------------------------------------------------------------------------
  function bit is_child();
    return m_base != null;
  endfunction : is_child

  //----------------------------------------------------------------------------
  // Function: take
  //
  // Acquire ~n~ credits at ~at~; reports protocol error if insufficient free.
  //----------------------------------------------------------------------------
  extern function bit take(int n = 1, longint at = -1);

  //----------------------------------------------------------------------------
  // Function: try_take
  //
  // Acquire ~n~ credits if free (~1~), else increment ~denied~ (~0~).
  //----------------------------------------------------------------------------
  extern function bit try_take(int n = 1, longint at = -1);

  //----------------------------------------------------------------------------
  // Function: give
  //
  // Return ~n~ credits held by this holder at ~at~.
  //----------------------------------------------------------------------------
  extern function bit give(int n = 1, longint at = -1);

  //----------------------------------------------------------------------------
  // Function: allow_held_at_end
  //
  // Suppress end-of-test credit leak error when ~allow=1~.
  //----------------------------------------------------------------------------
  function void allow_held_at_end(bit allow);
    std_perf_credit_pool p = m_pool();
    p.m_allow_held = allow;
  endfunction : allow_held_at_end

  //----------------------------------------------------------------------------
  // Function: name
  //
  // Return pool or holder name.
  //----------------------------------------------------------------------------
  function string name();
    return m_name;
  endfunction : name

  //----------------------------------------------------------------------------
  // Function: size
  //
  // Return total pool capacity.
  //----------------------------------------------------------------------------
  function int size();
    return m_size;
  endfunction : size

  //----------------------------------------------------------------------------
  // Function: held
  //
  // Return units currently held (whole pool on base, own units on holder).
  //----------------------------------------------------------------------------
  function int held();
    return m_held;
  endfunction : held

  //----------------------------------------------------------------------------
  // Function: free_now
  //
  // Return units currently free in the shared pool.
  //----------------------------------------------------------------------------
  function int free_now();
    std_perf_credit_pool p = m_pool();
    return m_size - p.m_held;
  endfunction : free_now

  //----------------------------------------------------------------------------
  // Function: denied
  //
  // Return denied <try_take> count.
  //----------------------------------------------------------------------------
  function longint denied();
    return denied_c.value();
  endfunction : denied

  //----------------------------------------------------------------------------
  // Function: min_free
  //
  // Return minimum free units observed in the pool up to ~at~.
  //----------------------------------------------------------------------------
  extern function int min_free(longint at = -1);

  //----------------------------------------------------------------------------
  // Function: mean_in_use
  //
  // Return time-weighted mean held units up to ~at~.
  //----------------------------------------------------------------------------
  function real mean_in_use(longint at = -1);
    sync(at);
    return in_use_g.stat("mean");
  endfunction : mean_in_use

  //----------------------------------------------------------------------------
  // Function: frac_exhausted
  //
  // Return fraction of time all ~size~ units of the pool were held up to ~at~.
  //----------------------------------------------------------------------------
  extern function real frac_exhausted(longint at = -1);

  //----------------------------------------------------------------------------
  // Function: sync
  //
  // Extend occupancy gauge integration to ~at~.
  //----------------------------------------------------------------------------
  function void sync(longint at = -1);
    in_use_g.set(m_held, at);
  endfunction : sync

  //----------------------------------------------------------------------------
  // Function: describe
  //
  // Describe credit leak checker.
  //----------------------------------------------------------------------------
  virtual function string describe();
    return {m_name, " credit leak check"};
  endfunction : describe

  //----------------------------------------------------------------------------
  // Function: final_check
  //
  // Verify zero unreturned credits remain at <std_perf::finish>.
  //----------------------------------------------------------------------------
  extern virtual function void final_check();

  protected function std_perf_credit_pool m_pool();
    return (m_base != null) ? m_base : this;
  endfunction : m_pool

endclass : std_perf_credit_pool

// Implementation of std_perf_credit_pool::new.
function std_perf_credit_pool::new(string name, int size, std_perf_credit_pool base = null, string suffix = "",
                                   string labels = "");
  super.new();
  m_name = {name, suffix};
  m_size = size;
  m_base = base;
  if (base != null) begin
    in_use_g = base.in_use_g.by(labels);
    denied_c = base.denied_c.by(labels);
    return;
  end
  if (size <= 0) begin
    std_perf_msg::error("STD_PERF_CREDIT", $sformatf("%s: size must be > 0, got %0d", name, size));
  end
  in_use_g = new({name, ".in_use"});
  denied_c = new({name, ".denied"});
  in_use_g.set(0);
  std_perf_registry::add_checker(this);
endfunction : new

// Implementation of std_perf_credit_pool::by.
function std_perf_credit_pool std_perf_credit_pool::by(string labels);
  std_perf_gauge g;
  string base_n;
  string suffix;
  if (m_base != null) begin
    std_perf_msg::error("STD_PERF_CREDIT", {m_name, ": already a labelled holder; label the pool"});
    return this;
  end
  g = in_use_g.by(labels);
  if (g == in_use_g) begin
    return this;
  end
  base_n = in_use_g.name();
  suffix = g.name().substr(base_n.len(), g.name().len() - 1);
  if (!m_by.exists(suffix)) begin
    m_by[suffix] = new(m_name, m_size, this, suffix, labels);
    m_by[suffix].in_use_g.set(0);
  end
  return m_by[suffix];
endfunction : by

// Implementation of std_perf_credit_pool::take.
function bit std_perf_credit_pool::take(int n = 1, longint at = -1);
  std_perf_credit_pool p = m_pool();
  if (n <= 0 || (p.m_held + n) > m_size) begin
    std_perf_msg::error("STD_PERF_CREDIT", $sformatf("%s: take(%0d) with %0d of %0d free", m_name, n,
                                                     m_size - p.m_held, m_size));
    return 1'b0;
  end
  m_held += n;
  if (m_base != null) begin
    m_base.m_held += n;
  end else begin
    m_own += n;
  end
  in_use_g.set(m_held, at);
  return 1'b1;
endfunction : take

// Implementation of std_perf_credit_pool::try_take.
function bit std_perf_credit_pool::try_take(int n = 1, longint at = -1);
  std_perf_credit_pool p = m_pool();
  if (n > 0 && (p.m_held + n) <= m_size) begin
    return take(n, at);
  end
  denied_c.add(1);
  return 1'b0;
endfunction : try_take

// Implementation of std_perf_credit_pool::give.
function bit std_perf_credit_pool::give(int n = 1, longint at = -1);
  int mine = (m_base != null) ? m_held : m_own;
  if (n <= 0 || n > mine) begin
    std_perf_msg::error("STD_PERF_CREDIT", (m_base == null && m_own != m_held)
        ? $sformatf("%s: give(%0d) with only %0d held directly (labelled holders give their own)", m_name, n, mine)
        : $sformatf("%s: give(%0d) with only %0d held", m_name, n, mine));
    return 1'b0;
  end
  m_held -= n;
  if (m_base != null) begin
    m_base.m_held -= n;
  end else begin
    m_own -= n;
  end
  in_use_g.set(m_held, at);
  return 1'b1;
endfunction : give

// Implementation of std_perf_credit_pool::min_free.
function int std_perf_credit_pool::min_free(longint at = -1);
  std_perf_credit_pool p = m_pool();
  p.sync(at);
  return m_size - int'(p.in_use_g.stat("max"));
endfunction : min_free

// Implementation of std_perf_credit_pool::frac_exhausted.
function real std_perf_credit_pool::frac_exhausted(longint at = -1);
  std_perf_credit_pool p = m_pool();
  p.sync(at);
  return p.in_use_g.frac_at_least(m_size);
endfunction : frac_exhausted

// Implementation of std_perf_credit_pool::final_check.
function void std_perf_credit_pool::final_check();
  string who = "";
  sync();
  if (m_held == 0 || m_allow_held) begin
    return;
  end
  if (m_own != 0) begin
    who = $sformatf(" %s: %0d", m_name, m_own);
  end
  foreach (m_by[k]) begin
    if (m_by[k].m_held != 0) begin
      who = {who, $sformatf(" %s: %0d", m_by[k].name(), m_by[k].m_held)};
    end
  end
  std_perf_msg::error("STD_PERF_CREDIT", $sformatf("%s: %0d of %0d units still held at the end (leak), held by%s",
                                                   m_name, m_held, m_size, who));
endfunction : final_check

`endif // STD_PERF_CREDIT_POOL_SVH
