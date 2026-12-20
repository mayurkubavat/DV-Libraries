//------------------------------------------------------------------------------
// CLASS: std_perf_qos
//
// Per-class SLA targets, traffic share bounds, starvation limits, and Jain
// fairness evaluation over any labelled metric (~qos~, ~vc~, ~req~, ~op~).
//
// CONTRACT:
//   * [qos.class] Aggregates all children of ~metric~ matching ~<label_key>=<v>~
//     without mutating or creating registry entries.
//   * [qos.share] <share> returns ~count(cls) / sum_c count(c)~ (~0~ if empty).
//   * [qos.fair] <fairness> returns Jain's fairness index across observed
//     classes.
//   * [qos.check] <check> (run at <std_perf::finish>) evaluates all <target>,
//     <min_share>, and <max_latency> rules as counted SLA checks; targets on
//     unobserved classes fail explicitly.
//------------------------------------------------------------------------------
`ifndef STD_PERF_QOS_SVH
`define STD_PERF_QOS_SVH

// Per-class QoS SLA, share, and fairness verifier.
class std_perf_qos extends std_perf_checker;

  protected string        m_metric = "";
  protected string        m_key    = "";
  protected string        m_t_cls[$]  = '{};
  protected string        m_t_stat[$] = '{};
  protected std_perf_op_e m_t_op[$]   = '{};
  protected real          m_t_lim[$]  = '{};
  protected string        m_t_why[$]  = '{};
  protected string        m_s_cls[$]  = '{};
  protected real          m_s_min[$]  = '{};
  protected real          m_max_lat   = -1.0;

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Create QoS verifier over ~metric~ partitioned by ~label_key~.
  //----------------------------------------------------------------------------
  extern function new(string metric, string label_key);

  //----------------------------------------------------------------------------
  // Function: target
  //
  // Add SLA target ~stat~ ~op~ ~limit~ on class ~cls~.
  //----------------------------------------------------------------------------
  extern function void target(string cls, string stat, std_perf_op_e op, real limit, string why = "");

  //----------------------------------------------------------------------------
  // Function: min_share
  //
  // Require class ~cls~ to receive at least ~frac~ (~0..1~) of total count.
  //----------------------------------------------------------------------------
  function void min_share(string cls, real frac);
    m_s_cls.push_back(cls);
    m_s_min.push_back(frac);
  endfunction : min_share

  //----------------------------------------------------------------------------
  // Function: max_latency
  //
  // Require every observed class's ~max~ to stay ~<= limit~ (anti-starvation).
  //----------------------------------------------------------------------------
  function void max_latency(real limit);
    m_max_lat = limit;
  endfunction : max_latency

  //----------------------------------------------------------------------------
  // Function: classes
  //
  // Populate ~out~ with distinct class values observed in first-seen order.
  //----------------------------------------------------------------------------
  extern function void classes(ref string out[$]);

  //----------------------------------------------------------------------------
  // Function: class_metric
  //
  // Return child metric name when class ~cls~ maps to a single ~{key=cls}~
  // child, else ~""~.
  //----------------------------------------------------------------------------
  extern function string class_metric(string cls);

  //----------------------------------------------------------------------------
  // Function: try_get
  //
  // Non-erroring stat lookup for class ~cls~; returns ~1~ on success.
  //----------------------------------------------------------------------------
  extern function bit try_get(string cls, string stat, output real v);

  //----------------------------------------------------------------------------
  // Function: get
  //
  // Return ~stat~ of class ~cls~ (~0.0~ if ~cls~ was never seen; error on
  // invalid ~stat~).
  //----------------------------------------------------------------------------
  extern function real get(string cls, string stat);

  //----------------------------------------------------------------------------
  // Function: share
  //
  // Return fraction of total samples belonging to class ~cls~.
  //----------------------------------------------------------------------------
  extern function real share(string cls);

  //----------------------------------------------------------------------------
  // Function: fairness
  //
  // Return Jain's fairness index across observed class sample counts.
  //----------------------------------------------------------------------------
  extern function real fairness();

  //----------------------------------------------------------------------------
  // Function: describe
  //
  // Return human-readable summary of this QoS checker.
  //----------------------------------------------------------------------------
  virtual function string describe();
    return {m_metric, " QoS targets by ", m_key};
  endfunction : describe

  //----------------------------------------------------------------------------
  // Function: check
  //
  // Evaluate all configured targets, share floors, and starvation limits.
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

  extern protected function bit m_class_seen(string cls);

endclass : std_perf_qos

// Implementation of std_perf_qos::new.
function std_perf_qos::new(string metric, string label_key);
  super.new();
  m_metric = metric;
  m_key = label_key;
  std_perf_registry::add_checker(this);
endfunction : new

// Implementation of std_perf_qos::target.
function void std_perf_qos::target(string cls, string stat, std_perf_op_e op, real limit, string why = "");
  m_t_cls.push_back(cls);
  m_t_stat.push_back(stat);
  m_t_op.push_back(op);
  m_t_lim.push_back(limit);
  m_t_why.push_back(why);
endfunction : target

// Implementation of std_perf_qos::classes.
function void std_perf_qos::classes(ref string out[$]);
  chandle b = std_perf_find(m_metric);
  out.delete();
  if (b == null) begin
    return;
  end
  for (int i = 0; i < std_perf_child_count(b); i++) begin
    string v = std_perf_label(std_perf_child_at(b, i), m_key);
    bit seen = 1'b0;
    if (v == "") begin
      continue;
    end
    foreach (out[j]) begin
      if (out[j] == v) begin
        seen = 1'b1;
      end
    end
    if (!seen) begin
      out.push_back(v);
    end
  end
endfunction : classes

// Implementation of std_perf_qos::class_metric.
function string std_perf_qos::class_metric(string cls);
  string nm = {m_metric, "{", m_key, "=", cls, "}"};
  chandle b = std_perf_find(m_metric);
  int n = 0;
  if (b == null) begin
    return "";
  end
  for (int i = 0; i < std_perf_child_count(b); i++) begin
    if (std_perf_label(std_perf_child_at(b, i), m_key) == cls) begin
      n++;
    end
  end
  return (n == 1 && std_perf_find(nm) != null) ? nm : "";
endfunction : class_metric

// Implementation of std_perf_qos::try_get.
function bit std_perf_qos::try_get(string cls, string stat, output real v);
  chandle b = std_perf_find(m_metric);
  v = 0.0;
  if (b == null) begin
    return 1'b0;
  end
  return std_perf_class_stat(b, m_key, cls, stat, v) == 0;
endfunction : try_get

// Implementation of std_perf_qos::get.
function real std_perf_qos::get(string cls, string stat);
  real v;
  bit ok = try_get(cls, stat, v);
  if (!ok && m_class_seen(cls)) begin
    std_perf_msg::error("STD_PERF_QOS", dv_dpi_last_error());
  end
  return v;
endfunction : get

// Implementation of std_perf_qos::m_class_seen.
function bit std_perf_qos::m_class_seen(string cls);
  string cl[$];
  classes(cl);
  foreach (cl[i]) begin
    if (cl[i] == cls) begin
      return 1'b1;
    end
  end
  return 1'b0;
endfunction : m_class_seen

// Implementation of std_perf_qos::share.
function real std_perf_qos::share(string cls);
  string cl[$];
  real tot = 0.0;
  classes(cl);
  foreach (cl[i]) begin
    tot += get(cl[i], "count");
  end
  return (tot <= 0.0) ? 0.0 : (get(cls, "count") / tot);
endfunction : share

// Implementation of std_perf_qos::fairness.
function real std_perf_qos::fairness();
  string cl[$];
  real x[$];
  classes(cl);
  foreach (cl[i]) begin
    x.push_back(get(cl[i], "count"));
  end
  return std_perf::jain(x);
endfunction : fairness

// Implementation of std_perf_qos::check.
function bit std_perf_qos::check();
  bit ok = 1'b1;
  string cl[$];
  foreach (m_t_cls[i]) begin
    real v;
    bit have = try_get(m_t_cls[i], m_t_stat[i], v);
    ok &= std_perf::check_value({m_metric, " ", m_key, "=", m_t_cls[i], " ", m_t_stat[i]}, have, v, m_t_op[i],
                                m_t_lim[i], m_t_why[i],
                                m_class_seen(m_t_cls[i]) ? dv_dpi_last_error() : "class never seen");
  end
  foreach (m_s_cls[i]) begin
    ok &= std_perf::check_value({m_metric, " share of ", m_key, "=", m_s_cls[i]}, 1'b1, share(m_s_cls[i]), STD_GE,
                                m_s_min[i], "");
  end
  if (m_max_lat >= 0.0) begin
    classes(cl);
    foreach (cl[i]) begin
      ok &= std_perf::check_value({m_metric, " ", m_key, "=", cl[i], " max"}, 1'b1, get(cl[i], "max"), STD_LE,
                                  m_max_lat, "starvation limit");
    end
  end
  return ok;
endfunction : check

`endif // STD_PERF_QOS_SVH
