//------------------------------------------------------------------------------
// CLASS: std_perf_metric
//
// Abstract base handle wrapping one named metric entry in the C DPI registry.
//
// CONTRACT:
//   * [metric.unique] Metric names are globally unique; creating a duplicate
//     reports an error via <std_perf_msg::error>.
//   * [metric.record] Recording is gated by both <std_perf::roi> and <enable>.
//   * [metric.reset] <reset> clears recorded samples while keeping live state
//     (open spans, current gauge level).
//   * [labels.canon] Label sets (~"k=v[,k=v]"~) canonicalize keys in sorted
//     order (~"<name>{a=1,b=2}"~) and propagate recorded events to the parent.
//------------------------------------------------------------------------------
`ifndef STD_PERF_METRIC_SVH
`define STD_PERF_METRIC_SVH

typedef class std_perf;

// Abstract base class for all C-backed metric handles.
virtual class std_perf_metric;

  protected chandle m_h             = null;
  protected string  m_name          = "";
  local bit         m_overflow_told = 1'b0;

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Initialize base <std_perf_metric> fields.
  //----------------------------------------------------------------------------
  function new();
  endfunction : new

  //----------------------------------------------------------------------------
  // Function: name
  //
  // Return the full registered metric name (including ~{labels}~ on a child).
  //----------------------------------------------------------------------------
  function string name();
    return m_name;
  endfunction : name

  //----------------------------------------------------------------------------
  // Function: handle
  //
  // Return the underlying C registry ~chandle~.
  //----------------------------------------------------------------------------
  function chandle handle();
    return m_h;
  endfunction : handle

  //----------------------------------------------------------------------------
  // Function: kind
  //
  // Return the metric kind string (~"hist"~, ~"span"~, ~"rate"~, etc.).
  //----------------------------------------------------------------------------
  function string kind();
    return std_perf_kind(m_h);
  endfunction : kind

  //----------------------------------------------------------------------------
  // Function: enable
  //
  // Enable (~en=1~) or pause (~en=0~) sample recording on this metric.
  //----------------------------------------------------------------------------
  function void enable(bit en);
    void'(std_perf_enable(m_h, int'(en)));
  endfunction : enable

  //----------------------------------------------------------------------------
  // Function: reset
  //
  // Clear accumulated statistics while preserving live state.
  //----------------------------------------------------------------------------
  function void reset();
    void'(std_perf_reset(m_h));
  endfunction : reset

  //----------------------------------------------------------------------------
  // Function: stat
  //
  // Query statistic ~s~ (e.g. ~"p99"~, ~"mean"~); reports an error if unknown.
  //----------------------------------------------------------------------------
  extern function real stat(string s);

  //----------------------------------------------------------------------------
  // Function: n_children
  //
  // Return the number of labelled child metrics created under this metric.
  //----------------------------------------------------------------------------
  function int n_children();
    return std_perf_child_count(m_h);
  endfunction : n_children

  //----------------------------------------------------------------------------
  // Function: child_name
  //
  // Return the full name of labelled child ~i~.
  //----------------------------------------------------------------------------
  function string child_name(int i);
    return std_perf_name(std_perf_child_at(m_h, i));
  endfunction : child_name

  //----------------------------------------------------------------------------
  // Function: label
  //
  // Return the value of label ~key~ on a child metric (~""~ if absent).
  //----------------------------------------------------------------------------
  function string label(string key);
    return std_perf_label(m_h, key);
  endfunction : label

  //----------------------------------------------------------------------------
  // Function: is_child
  //
  // Return ~1~ if this metric is a labelled child of another metric.
  //----------------------------------------------------------------------------
  function bit is_child();
    return std_perf_parent(m_h) != null;
  endfunction : is_child

  extern protected function void bind_handle(string name, chandle h);
  extern protected function void adopt(chandle h);
  extern protected function chandle child_h(string labels);

endclass : std_perf_metric

// Implementation of std_perf_metric::stat.
function real std_perf_metric::stat(string s);
  real v;
  if (std_perf_stat_h(m_h, s, v) != 0) begin
    std_perf_msg::error("STD_PERF", dv_dpi_last_error());
  end
  return v;
endfunction : stat

// Implementation of std_perf_metric::bind_handle.
function void std_perf_metric::bind_handle(string name, chandle h);
  m_name = name;
  m_h = h;
  if (h == null) begin
    std_perf_msg::error("STD_PERF", dv_dpi_last_error());
  end
endfunction : bind_handle

// Implementation of std_perf_metric::adopt.
function void std_perf_metric::adopt(chandle h);
  m_h = h;
  m_name = std_perf_name(h);
endfunction : adopt

// Implementation of std_perf_metric::child_h.
function chandle std_perf_metric::child_h(string labels);
  chandle c = std_perf_child(m_h, labels);
  if (c == null) begin
    std_perf_msg::error("STD_PERF_LABEL", dv_dpi_last_error());
    return null;
  end
  if (std_perf_child_overflows(m_h) == 1 && !m_overflow_told) begin
    m_overflow_told = 1'b1;
    std_perf_msg::error("STD_PERF_LABEL", $sformatf(
        "%s: more than %0d label sets; new sets are counted under {overflow=true} (+PERF_MAX_LABELS)",
        m_name, std_perf_cfg::max_labels));
  end
  return c;
endfunction : child_h

`endif // STD_PERF_METRIC_SVH
