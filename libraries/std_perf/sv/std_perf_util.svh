//------------------------------------------------------------------------------
// CLASS: std_perf_util
//
// Hierarchical top-down cycle attribution tree with culprit blame accounting.
//
// CONTRACT:
//   * [util.names] Reason names obey <std_perf_bins> rules and reserve ~"blame"~.
//   * [util.path] <cycle_path> charges ~n~ cycles down dotted ~"a.b.c"~ reason
//     paths and attributes optional ~blame~ at every level.
//   * [util.blame] <top_blame> returns the culprit with maximum blamed cycles
//     for ~reason~ (~""~ when none).
//   * [util.check] <check> (run automatically at <std_perf::finish>) verifies
//     that every child sub-tree total equals its parent reason count.
//------------------------------------------------------------------------------
`ifndef STD_PERF_UTIL_SVH
`define STD_PERF_UTIL_SVH

// Hierarchical cycle utilization and stall blame tree.
class std_perf_util extends std_perf_checker;

  protected string           m_name    = "";
  protected string           m_reason[$] = '{};
  protected std_perf_bins    m_bins    = null;
  protected std_perf_counter m_blame   = null;
  protected std_perf_util    m_child[string];
  protected string           m_blame_by[string][$];

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Create attribution tree ~name~ with comma-separated ~reasons_csv~.
  //----------------------------------------------------------------------------
  extern function new(string name, string reasons_csv);

  //----------------------------------------------------------------------------
  // Function: name
  //
  // Return attribution node name.
  //----------------------------------------------------------------------------
  function string name();
    return m_name;
  endfunction : name

  //----------------------------------------------------------------------------
  // Function: get_bins
  //
  // Return underlying <std_perf_bins> metric handle.
  //----------------------------------------------------------------------------
  function std_perf_bins get_bins();
    return m_bins;
  endfunction : get_bins

  //----------------------------------------------------------------------------
  // Function: child
  //
  // Return or create sub-reason breakdown ~sub_csv~ under ~reason~.
  //----------------------------------------------------------------------------
  extern function std_perf_util child(string reason, string sub_csv);

  //----------------------------------------------------------------------------
  // Function: index
  //
  // Return 0-based index of ~reason~, or ~-1~ (with error) when unknown.
  //----------------------------------------------------------------------------
  extern function int index(string reason);

  //----------------------------------------------------------------------------
  // Function: add
  //
  // Charge ~n~ cycles to ~reason~ index with optional ~blame~ culprit.
  //----------------------------------------------------------------------------
  extern function void add(int reason, longint n = 1, string blame = "");

  //----------------------------------------------------------------------------
  // Function: cycle
  //
  // Charge 1 cycle to ~reason~ index with optional ~blame~ culprit.
  //----------------------------------------------------------------------------
  function void cycle(int reason, string blame = "");
    add(reason, 1, blame);
  endfunction : cycle

  //----------------------------------------------------------------------------
  // Function: cycle_path
  //
  // Charge ~n~ cycles down dotted ~path~ (~"backend.mem"~) with optional ~blame~.
  //----------------------------------------------------------------------------
  extern function void cycle_path(string path, longint n = 1, string blame = "");

  //----------------------------------------------------------------------------
  // Function: frac
  //
  // Return fraction of total cycles attributed to ~reason~.
  //----------------------------------------------------------------------------
  function real frac(string reason);
    return m_bins.frac(reason);
  endfunction : frac

  //----------------------------------------------------------------------------
  // Function: count
  //
  // Return cycle count attributed to ~reason~.
  //----------------------------------------------------------------------------
  function longint count(string reason);
    return m_bins.count(reason);
  endfunction : count

  //----------------------------------------------------------------------------
  // Function: total
  //
  // Return total cycles attributed at this tree node.
  //----------------------------------------------------------------------------
  function longint total();
    return m_bins.total();
  endfunction : total

  //----------------------------------------------------------------------------
  // Function: blame_count
  //
  // Return cycles of ~reason~ blamed on ~culprit~.
  //----------------------------------------------------------------------------
  extern function longint blame_count(string reason, string culprit);

  //----------------------------------------------------------------------------
  // Function: top_blame
  //
  // Return highest-count culprit for ~reason~ (~""~ if none).
  //----------------------------------------------------------------------------
  extern function string top_blame(string reason);

  //----------------------------------------------------------------------------
  // Function: describe
  //
  // Describe attribution tree checker.
  //----------------------------------------------------------------------------
  virtual function string describe();
    return {m_name, " attribution tree"};
  endfunction : describe

  //----------------------------------------------------------------------------
  // Function: check
  //
  // Verify parent/child cycle count conservation across all sub-trees.
  //----------------------------------------------------------------------------
  extern function bit check();

  //----------------------------------------------------------------------------
  // Function: final_check
  //
  // Execute <check> at <std_perf::finish>.
  //----------------------------------------------------------------------------
  virtual function void final_check();
    void'(check());
  endfunction : final_check

  extern protected function bit m_has_blame(string r, string b);

endclass : std_perf_util

// Implementation of std_perf_util::new.
function std_perf_util::new(string name, string reasons_csv);
  super.new();
  m_name = name;
  m_bins = new(name, reasons_csv);
  m_blame = new({name, ".blame"});
  foreach (m_bins.names[i]) begin
    if (m_bins.names[i] == "blame") begin
      std_perf_msg::error("STD_PERF_UTIL", {name, ": 'blame' is reserved and cannot be a reason"});
    end
    m_reason.push_back(m_bins.names[i]);
  end
  std_perf_registry::add_checker(this);
endfunction : new

// Implementation of std_perf_util::child.
function std_perf_util std_perf_util::child(string reason, string sub_csv);
  if (index(reason) < 0) begin
    return null;
  end
  if (!m_child.exists(reason)) begin
    m_child[reason] = new({m_name, ".", reason}, sub_csv);
  end
  return m_child[reason];
endfunction : child

// Implementation of std_perf_util::index.
function int std_perf_util::index(string reason);
  foreach (m_reason[i]) begin
    if (m_reason[i] == reason) begin
      return i;
    end
  end
  std_perf_msg::error("STD_PERF_UTIL", $sformatf("%s has no reason '%s'", m_name, reason));
  return -1;
endfunction : index

// Implementation of std_perf_util::add.
function void std_perf_util::add(int reason, longint n = 1, string blame = "");
  if (reason < 0 || reason >= m_reason.size()) begin
    std_perf_msg::error("STD_PERF_UTIL", $sformatf("%s: reason index %0d out of range", m_name, reason));
    return;
  end
  m_bins.add(reason, n);
  if (blame != "") begin
    string r = m_reason[reason];
    m_blame.by({"by=", blame, ",reason=", r}).add(n);
    if (!m_has_blame(r, blame)) begin
      if (!m_blame_by.exists(r)) begin
        m_blame_by[r] = '{};
      end
      m_blame_by[r].push_back(blame);
    end
  end
endfunction : add

// Implementation of std_perf_util::cycle_path.
function void std_perf_util::cycle_path(string path, longint n = 1, string blame = "");
  int dot = -1;
  string head;
  string rest;
  int idx;
  for (int i = 0; i < path.len(); i++) begin
    if (path.substr(i, i) == ".") begin
      dot = i;
      break;
    end
  end
  head = (dot < 0) ? path : path.substr(0, dot - 1);
  rest = (dot < 0) ? "" : path.substr(dot + 1, path.len() - 1);
  idx = index(head);
  if (idx < 0) begin
    return;
  end
  add(idx, n, blame);
  if (rest != "") begin
    if (!m_child.exists(head)) begin
      std_perf_msg::error("STD_PERF_UTIL", $sformatf("%s: '%s' has no sub-reasons (path '%s')", m_name, head, path));
      return;
    end
    m_child[head].cycle_path(rest, n, blame);
  end
endfunction : cycle_path

// Implementation of std_perf_util::blame_count.
function longint std_perf_util::blame_count(string reason, string culprit);
  chandle h = std_perf_find({m_name, ".blame{by=", culprit, ",reason=", reason, "}"});
  real v = 0.0;
  if (h == null) begin
    return 0;
  end
  void'(std_perf_stat_h(h, "value", v));
  return longint'(v);
endfunction : blame_count

// Implementation of std_perf_util::top_blame.
function string std_perf_util::top_blame(string reason);
  string best = "";
  longint bn = 0;
  if (!m_blame_by.exists(reason)) begin
    return "";
  end
  foreach (m_blame_by[reason][i]) begin
    longint c = blame_count(reason, m_blame_by[reason][i]);
    if (c > bn) begin
      bn = c;
      best = m_blame_by[reason][i];
    end
  end
  return best;
endfunction : top_blame

// Implementation of std_perf_util::check.
function bit std_perf_util::check();
  bit ok = 1'b1;
  foreach (m_child[r]) begin
    longint mine = count(r);
    longint theirs = m_child[r].total();
    if (mine != theirs) begin
      std_perf_msg::error("STD_PERF_UTIL", $sformatf(
          "%s: %0d cycles of '%s' but %0d cycles in its sub-reasons (%s)", m_name, mine, r, theirs,
          m_child[r].name()));
      ok = 1'b0;
    end
  end
  return ok;
endfunction : check

// Implementation of std_perf_util::m_has_blame.
function bit std_perf_util::m_has_blame(string r, string b);
  if (!m_blame_by.exists(r)) begin
    return 1'b0;
  end
  foreach (m_blame_by[r][i]) begin
    string cur_b = m_blame_by[r][i];
    if (cur_b == b) begin
      return 1'b1;
    end
  end
  return 1'b0;
endfunction : m_has_blame

`endif // STD_PERF_UTIL_SVH
