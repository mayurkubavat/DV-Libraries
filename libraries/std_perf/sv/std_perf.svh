//------------------------------------------------------------------------------
// CLASS: std_perf
//
// Static testbench facade for ROI gating, metric queries, SLA expectations,
// budget file verification, snapshots, regions, watchdogs, and JSON/trace
// reporting.
//
// CONTRACT:
//   * Every SLA check (<expect_stat>, <expect_between>, <expect_ratio>,
//     <expect_equal>, <expect_littles>, <check_budget_file>, and QoS targets)
//     increments ~n_budget_pass~ or ~n_budget_fail~ and emits one ~PASS~ or
//     ~FAIL~ diagnostic line.
//   * Checks on missing metrics or stats fail loudly; <check_budget_file> skips
//     absent metrics unless ~strict=1~.
//   * <passed> returns ~1~ iff ~n_budget_fail == 0~ and
//     ~std_perf_msg::n_errors == 0~.
//------------------------------------------------------------------------------
`ifndef STD_PERF_SVH
`define STD_PERF_SVH

// Static entry-point facade for std_perf_pkg.
class std_perf;

  static int n_budget_fail    = 0;
  static int n_budget_pass    = 0;
  static bit budget_warn_only = 1'b0;

  protected static std_perf_watch m_watches[$] = '{};
  protected static bit            m_finished   = 1'b0;

  //----------------------------------------------------------------------------
  // Function: roi
  //
  // Enable (~on=1~) or pause (~on=0~) region-of-interest recording globally.
  //----------------------------------------------------------------------------
  static function void roi(bit on);
    std_perf_roi(int'(on));
    std_perf_cfg::roi_on = on;
  endfunction : roi

  //----------------------------------------------------------------------------
  // Function: reset_all
  //
  // Clear all recorded C and SV probe statistics while preserving open spans.
  //----------------------------------------------------------------------------
  static function void reset_all();
    std_perf_registry::clear_all();
    std_perf_reset_all();
  endfunction : reset_all

  //----------------------------------------------------------------------------
  // Function: start_measuring
  //
  // Clear warm-up statistics via <reset_all> and enable <roi>.
  //----------------------------------------------------------------------------
  static function void start_measuring();
    reset_all();
    roi(1'b1);
  endfunction : start_measuring

  //----------------------------------------------------------------------------
  // Function: now
  //
  // Return current simulation tick from <std_perf_time::now>.
  //----------------------------------------------------------------------------
  static function longint now();
    return std_perf_time::now();
  endfunction : now

  //----------------------------------------------------------------------------
  // Function: get
  //
  // Read ~stat~ of ~metric~; reports an error and returns ~0.0~ if not found.
  //----------------------------------------------------------------------------
  extern static function real get(string metric, string stat);

  //----------------------------------------------------------------------------
  // Function: has
  //
  // Return ~1~ if ~metric~ (including any canonicalized ~{k=v}~ child) exists.
  //----------------------------------------------------------------------------
  static function bit has(string metric);
    return std_perf_find(metric) != null;
  endfunction : has

  //----------------------------------------------------------------------------
  // Function: try_get
  //
  // Non-erroring stat lookup; returns ~1~ and populates ~v~ if available.
  //----------------------------------------------------------------------------
  static function bit try_get(string metric, string stat, output real v);
    return std_perf_stat(metric, stat, v) == 0;
  endfunction : try_get

  //----------------------------------------------------------------------------
  // Function: passed
  //
  // Return ~1~ iff zero budget checks failed and zero library errors occurred.
  //----------------------------------------------------------------------------
  static function bit passed();
    return (n_budget_fail == 0) && (std_perf_msg::n_errors == 0);
  endfunction : passed

  //----------------------------------------------------------------------------
  // Function: report_check
  //
  // Record check outcome ~ok~ and emit a ~PASS~ or ~FAIL~ message with ~line~.
  //----------------------------------------------------------------------------
  extern static function bit report_check(bit ok, string line);

  //----------------------------------------------------------------------------
  // Function: check_value
  //
  // Evaluate ~v op limit~ (or fail with ~missing~ when ~!have~) via <report_check>.
  //----------------------------------------------------------------------------
  extern static function bit check_value(string what, bit have, real v, std_perf_op_e op, real limit,
                                         string why = "", string missing = "value not available");

  //----------------------------------------------------------------------------
  // Function: expect_stat
  //
  // Check ~<metric>.<stat> <op> <limit>~.
  //----------------------------------------------------------------------------
  extern static function bit expect_stat(string metric, string stat, std_perf_op_e op, real limit, string why = "");

  //----------------------------------------------------------------------------
  // Function: expect_between
  //
  // Check ~lo <= <metric>.<stat> <= hi~.
  //----------------------------------------------------------------------------
  extern static function bit expect_between(string metric, string stat, real lo, real hi, string why = "");

  //----------------------------------------------------------------------------
  // Function: expect_ratio
  //
  // Check ~(<metric>.<stat> / reference) <op> ratio~.
  //----------------------------------------------------------------------------
  extern static function bit expect_ratio(string metric, string stat, real reference, std_perf_op_e op,
                                          real ratio, string why = "");

  //----------------------------------------------------------------------------
  // Function: expect_equal
  //
  // Check conservation ~|m1.s1 - m2.s2| <= tol * max(|m1.s1|, |m2.s2|)~.
  //----------------------------------------------------------------------------
  extern static function bit expect_equal(string m1, string s1, string m2, string s2, real tol = 0.0,
                                          string why = "");

  //----------------------------------------------------------------------------
  // Function: expect_littles
  //
  // Check Little's Law ~|littles_ratio - 1.0| <= tol~ on ~span_metric~.
  //----------------------------------------------------------------------------
  extern static function bit expect_littles(string span_metric, real tol = 0.05, string why = "");

  //----------------------------------------------------------------------------
  // Function: check_budget_file
  //
  // Parse and evaluate ~<metric> <stat> <op> <limit>~ lines from ~file~.
  //----------------------------------------------------------------------------
  extern static function int check_budget_file(string file, bit strict = 0);

  //----------------------------------------------------------------------------
  // Function: snapshot
  //
  // Capture and return a <std_perf_snapshot> at ~at~ (~-1~ = now).
  //----------------------------------------------------------------------------
  static function std_perf_snapshot snapshot(longint at = -1);
    std_perf_snapshot s = new(at);
    return s;
  endfunction : snapshot

  //----------------------------------------------------------------------------
  // Function: region
  //
  // Open and return a named <std_perf_region> at ~at~ (~-1~ = now).
  //----------------------------------------------------------------------------
  static function std_perf_region region(string name, longint at = -1);
    std_perf_region r = new(name, at);
    return r;
  endfunction : region

  //----------------------------------------------------------------------------
  // Function: watch
  //
  // Create and register a live <std_perf_watch> on ~metric~.~stat~.
  //----------------------------------------------------------------------------
  extern static function std_perf_watch watch(string metric, string stat, std_perf_op_e op, real limit,
                                              longint hold = 0, std_perf_action_e action = STD_PERF_ACT_ERROR,
                                              string why = "");

  //----------------------------------------------------------------------------
  // Function: watch_oldest
  //
  // Create and register a hang watchdog firing when oldest span > ~max_age~.
  //----------------------------------------------------------------------------
  extern static function std_perf_watch watch_oldest(string span_metric, longint max_age,
                                                     std_perf_action_e action = STD_PERF_ACT_ERROR, string why = "");

  //----------------------------------------------------------------------------
  // Function: add_watch
  //
  // Register custom <std_perf_watch> ~w~ for polling and end-of-test checks.
  //----------------------------------------------------------------------------
  static function void add_watch(std_perf_watch w);
    m_watches.push_back(w);
    std_perf_registry::add_checker(w);
  endfunction : add_watch

  //----------------------------------------------------------------------------
  // Function: poll
  //
  // Flush probes and evaluate all registered watches at ~at~ (~-1~ = now).
  //----------------------------------------------------------------------------
  extern static function void poll(longint at = -1);

  //----------------------------------------------------------------------------
  // Function: n_watches
  //
  // Return count of registered watches.
  //----------------------------------------------------------------------------
  static function int n_watches();
    return m_watches.size();
  endfunction : n_watches

  //----------------------------------------------------------------------------
  // Function: flush_probes
  //
  // Flush all registered <std_perf_flushable> probe hooks to the C core.
  //----------------------------------------------------------------------------
  static function void flush_probes();
    std_perf_registry::flush_all();
  endfunction : flush_probes

  //----------------------------------------------------------------------------
  // Function: finish
  //
  // Idempotent end-of-test entry point: flush probes, close open regions, run
  // checkers, evaluate ~+PERF_BUDGET~, emit summary/JSON ~+PERF_REPORT~, and
  // close any open trace.
  //----------------------------------------------------------------------------
  extern static function void finish();

  //----------------------------------------------------------------------------
  // Function: report
  //
  // Finalize rates and write metrics matching ~glob~ to ~file~ (~""~ = stdout).
  //----------------------------------------------------------------------------
  extern static function void report(string file = "", string glob = "*");

  //----------------------------------------------------------------------------
  // Function: trace_open
  //
  // Open Perfetto / Chrome trace-event JSON output at ~file~.
  //----------------------------------------------------------------------------
  extern static function void trace_open(string file, string glob = "*", longint max_events = 1000000,
                                         real scale = 1.0);

  //----------------------------------------------------------------------------
  // Function: trace_mark
  //
  // Emit instant marker ~name~ at tick ~t~ into the active trace.
  //----------------------------------------------------------------------------
  static function void trace_mark(string name, longint t);
    std_perf_trace_mark(name, t);
  endfunction : trace_mark

  //----------------------------------------------------------------------------
  // Function: trace_close
  //
  // Close active trace and return number of events written.
  //----------------------------------------------------------------------------
  static function longint trace_close();
    return std_perf_trace_close();
  endfunction : trace_close

  //----------------------------------------------------------------------------
  // Function: jain
  //
  // Compute Jain's fairness index ~(\sum x)^2 / (N * \sum x^2)~ (~1.0~ if empty
  // or all-zero).
  //----------------------------------------------------------------------------
  extern static function real jain(const ref real x[$]);

  extern protected static function bit m_read(string metric, string stat, output real v, output string missing);

endclass : std_perf

// Implementation of std_perf::get.
function real std_perf::get(string metric, string stat);
  real v;
  if (std_perf_stat(metric, stat, v) != 0) begin
    std_perf_msg::error("STD_PERF", dv_dpi_last_error());
  end
  return v;
endfunction : get

// Implementation of std_perf::report_check.
function bit std_perf::report_check(bit ok, string line);
  if (ok) begin
    n_budget_pass++;
    std_perf_msg::info("STD_PERF_CHECK", {"PASS ", line});
  end else begin
    n_budget_fail++;
    if (budget_warn_only) begin
      std_perf_msg::warn("STD_PERF_CHECK", {"FAIL ", line});
    end else begin
      std_perf_msg::error("STD_PERF_CHECK", {"FAIL ", line});
    end
  end
  return ok;
endfunction : report_check

// Implementation of std_perf::check_value.
function bit std_perf::check_value(string what, bit have, real v, std_perf_op_e op, real limit, string why = "",
                                   string missing = "value not available");
  if (!have) begin
    return report_check(1'b0, $sformatf("%s: not available (%s) %s", what, missing, why));
  end
  return report_check(std_perf_cmp(v, op, limit),
                      $sformatf("%s = %0g, limit %s %0g %s", what, v, std_perf_op_str(op), limit, why));
endfunction : check_value

// Implementation of std_perf::m_read.
function bit std_perf::m_read(string metric, string stat, output real v, output string missing);
  if (std_perf_stat(metric, stat, v) == 0) begin
    return 1'b1;
  end
  missing = dv_dpi_last_error();
  return 1'b0;
endfunction : m_read

// Implementation of std_perf::expect_stat.
function bit std_perf::expect_stat(string metric, string stat, std_perf_op_e op, real limit, string why = "");
  real v;
  string miss;
  bit have = m_read(metric, stat, v, miss);
  return check_value({metric, ".", stat}, have, v, op, limit, why, miss);
endfunction : expect_stat

// Implementation of std_perf::expect_between.
function bit std_perf::expect_between(string metric, string stat, real lo, real hi, string why = "");
  real v;
  string miss;
  if (!m_read(metric, stat, v, miss)) begin
    return check_value({metric, ".", stat}, 1'b0, 0.0, STD_GE, lo, why, miss);
  end
  return report_check((v >= lo) && (v <= hi),
                      $sformatf("%s.%s = %0g, limit in [%0g, %0g] %s", metric, stat, v, lo, hi, why));
endfunction : expect_between

// Implementation of std_perf::expect_ratio.
function bit std_perf::expect_ratio(string metric, string stat, real reference, std_perf_op_e op, real ratio,
                                    string why = "");
  real v;
  string miss = "reference is 0";
  bit ref_nz = (reference > 0.0) || (reference < 0.0);
  bit have = ref_nz && m_read(metric, stat, v, miss);
  return check_value($sformatf("%s.%s / %0g", metric, stat, reference), have, have ? (v / reference) : 0.0, op, ratio,
                     why, miss);
endfunction : expect_ratio

// Implementation of std_perf::expect_equal.
function bit std_perf::expect_equal(string m1, string s1, string m2, string s2, real tol = 0.0, string why = "");
  real a;
  real b;
  real d;
  real m;
  real abs_a;
  real abs_b;
  string miss;
  bit have = m_read(m1, s1, a, miss) && m_read(m2, s2, b, miss);
  d = (a > b) ? (a - b) : (b - a);
  abs_a = (a < 0.0) ? -a : a;
  abs_b = (b < 0.0) ? -b : b;
  m = (abs_a > abs_b) ? abs_a : abs_b;
  return check_value($sformatf("|%s.%s - %s.%s| (%0g vs %0g)", m1, s1, m2, s2, a, b), have, d, STD_LE, tol * m,
                     why, miss);
endfunction : expect_equal

// Implementation of std_perf::expect_littles.
function bit std_perf::expect_littles(string span_metric, real tol = 0.05, string why = "");
  real v;
  string miss;
  bit have = m_read(span_metric, "littles_ratio", v, miss);
  real err = (v > 1.0) ? (v - 1.0) : (1.0 - v);
  return check_value({span_metric, ".littles_ratio - 1"}, have, err, STD_LE, tol, why, miss);
endfunction : expect_littles

// Implementation of std_perf::check_budget_file.
function int std_perf::check_budget_file(string file, bit strict = 0);
  int fd;
  int n = 0;
  int rc;
  string line;
  string metric;
  string st;
  string op;
  real limit;
  std_perf_op_e e;
  fd = $fopen(file, "r");
  if (fd == 0) begin
    std_perf_msg::error("STD_PERF_BUDGET", {"cannot open ", file});
    return -1;
  end
  while ($fgets(line, fd) != 0) begin
    int i = 0;
    string ch;
    while (i < line.len() && (line.substr(i, i) == " " || line.substr(i, i) == "\t")) begin
      i++;
    end
    if (i == line.len()) begin
      continue;
    end
    ch = line.substr(i, i);
    if (ch == "#" || ch == "\n" || int'(ch[0]) == 32'sd13) begin
      continue;
    end
    rc = $sscanf(line, "%s %s %s %f", metric, st, op, limit);
    if (rc != 4) begin
      std_perf_msg::error("STD_PERF_BUDGET", {file, ": expected '<metric> <stat> <op> <limit>' in: ", line});
      continue;
    end
    case (op)
      "<=": e = STD_LE;
      "<":  e = STD_LT;
      ">=": e = STD_GE;
      ">":  e = STD_GT;
      "==": e = STD_EQ;
      "!=": e = STD_NE;
      default: begin
        std_perf_msg::error("STD_PERF_BUDGET", {file, ": bad operator '", op, "' in: ", line});
        continue;
      end
    endcase
    if (!has(metric) && !strict) begin
      continue;
    end
    void'(expect_stat(metric, st, e, limit, {"(", file, ")"}));
    n++;
  end
  $fclose(fd);
  return n;
endfunction : check_budget_file

// Implementation of std_perf::watch.
function std_perf_watch std_perf::watch(string metric, string stat, std_perf_op_e op, real limit, longint hold = 0,
                                        std_perf_action_e action = STD_PERF_ACT_ERROR, string why = "");
  std_perf_watch w = new(metric, stat, op, limit, hold, action, why);
  add_watch(w);
  return w;
endfunction : watch

// Implementation of std_perf::watch_oldest.
function std_perf_watch std_perf::watch_oldest(string span_metric, longint max_age,
                                               std_perf_action_e action = STD_PERF_ACT_ERROR, string why = "");
  std_perf_watch w = new(span_metric, "", STD_GT, real'(max_age), 0, action, why, WATCH_OLDEST);
  add_watch(w);
  return w;
endfunction : watch_oldest

// Implementation of std_perf::poll.
function void std_perf::poll(longint at = -1);
  longint t = std_perf_time::resolve(at);
  if (m_watches.size() == 0) begin
    return;
  end
  std_perf_registry::flush_all();
  foreach (m_watches[i]) begin
    m_watches[i].check(t);
  end
endfunction : poll

// Implementation of std_perf::finish.
function void std_perf::finish();
  if (m_finished) begin
    return;
  end
  m_finished = 1'b1;
  std_perf_cfg::load();
  flush_probes();
  std_perf_region::close_all_open();
  std_perf_registry::check_all();
  if (std_perf_cfg::budget_file != "") begin
    void'(check_budget_file(std_perf_cfg::budget_file));
  end
  if (std_perf_cfg::level > 0) begin
    report();
  end
  if (std_perf_cfg::report_file != "") begin
    report(std_perf_cfg::report_file);
  end
  void'(std_perf_trace_close());
  std_perf_msg::info("STD_PERF", $sformatf("%0d checks passed, %0d failed", n_budget_pass, n_budget_fail));
endfunction : finish

// Implementation of std_perf::report.
function void std_perf::report(string file = "", string glob = "*");
  std_perf_finalize();
  if (std_perf_report(file, glob) != 0) begin
    std_perf_msg::error("STD_PERF", dv_dpi_last_error());
  end
endfunction : report

// Implementation of std_perf::trace_open.
function void std_perf::trace_open(string file, string glob = "*", longint max_events = 1000000, real scale = 1.0);
  if (std_perf_trace_open(file, glob, max_events, scale) != 0) begin
    std_perf_msg::error("STD_PERF", dv_dpi_last_error());
  end
endfunction : trace_open

// Implementation of std_perf::jain.
function real std_perf::jain(const ref real x[$]);
  real s = 0.0;
  real s2 = 0.0;
  foreach (x[i]) begin
    s += x[i];
    s2 += x[i] * x[i];
  end
  return (s2 <= 0.0) ? 1.0 : ((s * s) / (real'(x.size()) * s2));
endfunction : jain

`endif // STD_PERF_SVH
