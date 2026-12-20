//------------------------------------------------------------------------------
// CLASS: std_perf_watch
//
// Live mid-simulation performance watchdog evaluated at each <std_perf::poll>.
// Detects deadlocks, queue overflow episodes, or sustained starvation at the
// cycle they occur rather than waiting for end-of-test.
//
// CONTRACT:
//   * [watch.poll] Evaluated by <std_perf::poll>, which flushes probes first.
//   * [watch.stat] ~WATCH_STAT~ fires when ~<metric>.<stat_name> <op> <limit>~
//     holds continuously for at least ~hold~ ticks.
//   * [watch.oldest] ~WATCH_OLDEST~ fires when the oldest open span exceeds
//     ~limit~ ticks.
//   * [watch.episode] Fires once per episode and re-arms only after a poll sees
//     the condition false.
//   * [watch.fire] Invokes ~action~, writes a Perfetto trace mark, increments
//     ~fired~, and calls <on_fire>.
//   * [watch.missing] Reports an error at <final_check> if ~metric~ never
//     existed during the run.
//------------------------------------------------------------------------------
`ifndef STD_PERF_WATCH_SVH
`define STD_PERF_WATCH_SVH

typedef enum int {
  WATCH_STAT   = 0,
  WATCH_OLDEST = 1
} std_perf_watch_kind_e;

// Live mid-run performance watchdog.
class std_perf_watch extends std_perf_checker;

  string                metric;
  string                stat_name;
  std_perf_op_e         op;
  real                  limit;
  longint               hold;
  std_perf_action_e     action;
  string                why;
  std_perf_watch_kind_e kind;

  int     fired;
  int     evaluated;
  real    last_value;
  longint last_fire_t = -1;

  protected longint m_since = -1;
  protected bit     m_armed = 1;

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Construct a watchdog on ~metric~.<stat_name> (or oldest span age).
  //----------------------------------------------------------------------------
  extern function new(string metric, string stat_name, std_perf_op_e op, real limit, longint hold = 0,
                      std_perf_action_e action = STD_PERF_ACT_ERROR, string why = "",
                      std_perf_watch_kind_e kind = WATCH_STAT);

  //----------------------------------------------------------------------------
  // Function: describe
  //
  // Return formatted condition description string.
  //----------------------------------------------------------------------------
  extern virtual function string describe();

  //----------------------------------------------------------------------------
  // Function: check
  //
  // Evaluate watchdog condition at timestamp ~t~.
  //----------------------------------------------------------------------------
  extern function void check(longint t);

  //----------------------------------------------------------------------------
  // Function: on_fire
  //
  // Subclass hook invoked whenever this watch triggers at ~(value, t)~.
  //----------------------------------------------------------------------------
  virtual function void on_fire(real value, longint t);
  endfunction : on_fire

  //----------------------------------------------------------------------------
  // Function: final_check
  //
  // Verify at end-of-test that the target ~metric~ was observed at least once.
  //----------------------------------------------------------------------------
  extern virtual function void final_check();

  extern protected function void m_fire(real v, longint t);

endclass : std_perf_watch

// Implementation of std_perf_watch::new.
function std_perf_watch::new(string metric, string stat_name, std_perf_op_e op, real limit, longint hold = 0,
                             std_perf_action_e action = STD_PERF_ACT_ERROR, string why = "",
                             std_perf_watch_kind_e kind = WATCH_STAT);
  super.new();
  this.metric = metric;
  this.stat_name = stat_name;
  this.op = op;
  this.limit = limit;
  this.hold = hold;
  this.action = action;
  this.why = why;
  this.kind = kind;
endfunction : new

// Implementation of std_perf_watch::describe.
function string std_perf_watch::describe();
  if (kind == WATCH_OLDEST) begin
    return $sformatf("%s oldest open span > %0g", metric, limit);
  end
  return $sformatf("%s.%s %s %0g for %0d", metric, stat_name, std_perf_op_str(op), limit, hold);
endfunction : describe

// Implementation of std_perf_watch::check.
function void std_perf_watch::check(longint t);
  chandle h = std_perf_find(metric);
  real v;
  bit cond;
  if (h == null) begin
    return;
  end
  evaluated++;
  if (kind == WATCH_OLDEST) begin
    longint age = std_perf_span_oldest_age(h, t);
    v = real'(age);
    cond = (age > longint'(limit));
  end else begin
    if (std_perf_stat_h(h, stat_name, v) != 0) begin
      std_perf_msg::error("STD_PERF_WATCH", dv_dpi_last_error());
      return;
    end
    cond = std_perf_cmp(v, op, limit);
  end
  last_value = v;
  if (!cond) begin
    m_since = -1;
    m_armed = 1'b1;
    return;
  end
  if (m_since < 0) begin
    m_since = t;
  end
  if (m_armed && (t - m_since) >= hold) begin
    m_armed = 1'b0;
    m_fire(v, t);
  end
endfunction : check

// Implementation of std_perf_watch::m_fire.
function void std_perf_watch::m_fire(real v, longint t);
  string msg = $sformatf("%s: value %0g at t=%0d %s", describe(), v, t, why);
  fired++;
  last_fire_t = t;
  std_perf_trace_mark({"watch ", metric}, t);
  case (action)
    STD_PERF_ACT_ERROR: std_perf_msg::error("STD_PERF_WATCH", msg);
    STD_PERF_ACT_WARN:  std_perf_msg::warn("STD_PERF_WATCH", msg);
    STD_PERF_ACT_INFO:  std_perf_msg::info("STD_PERF_WATCH", msg);
    STD_PERF_ACT_FATAL: begin
      std_perf_msg::error("STD_PERF_WATCH", msg);
      if (!std_perf_msg::catching) begin
        $fatal(1, "[STD_PERF_WATCH] %s", msg);
      end
    end
    STD_PERF_ACT_NONE: ;
    default: ;
  endcase
  on_fire(v, t);
endfunction : m_fire

// Implementation of std_perf_watch::final_check.
function void std_perf_watch::final_check();
  if (evaluated == 0) begin
    std_perf_msg::error("STD_PERF_WATCH", {"watch on '", metric, "' never saw the metric (wrong name?)"});
  end
endfunction : final_check

`endif // STD_PERF_WATCH_SVH
