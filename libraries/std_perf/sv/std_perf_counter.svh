//------------------------------------------------------------------------------
// CLASS: std_perf_counter
//
// Plain additive event counter (retries, NACKs, credit denials, protocol drops).
//
// CONTRACT:
//   * [counter.value] <add> increments by ~n~ (default ~1~); stats ~"value"~
//     and ~"count"~ return the accumulated value.
//------------------------------------------------------------------------------
`ifndef STD_PERF_COUNTER_SVH
`define STD_PERF_COUNTER_SVH

// Additive event counter metric handle.
class std_perf_counter extends std_perf_metric;

  protected std_perf_counter m_by[string];

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Create a counter metric named ~name~ initialized to ~0~.
  //----------------------------------------------------------------------------
  extern function new(string name, chandle wrap = null);

  //----------------------------------------------------------------------------
  // Function: by
  //
  // Return or create the labelled child counter for ~labels~.
  //----------------------------------------------------------------------------
  extern function std_perf_counter by(string labels);

  //----------------------------------------------------------------------------
  // Function: add
  //
  // Add ~n~ (default ~1~) to the counter.
  //----------------------------------------------------------------------------
  function void add(longint n = 1);
    std_perf_counter_add(m_h, n);
  endfunction : add

  //----------------------------------------------------------------------------
  // Function: value
  //
  // Return current counter value.
  //----------------------------------------------------------------------------
  function longint value();
    return longint'(stat("value"));
  endfunction : value

endclass : std_perf_counter

// Implementation of std_perf_counter::new.
function std_perf_counter::new(string name, chandle wrap = null);
  super.new();
  if (wrap != null) begin
    adopt(wrap);
  end else begin
    bind_handle(name, std_perf_counter_new(name));
  end
endfunction : new

// Implementation of std_perf_counter::by.
function std_perf_counter std_perf_counter::by(string labels);
  if (!m_by.exists(labels)) begin
    chandle c = child_h(labels);
    if (c == null) begin
      return this;
    end
    m_by[labels] = new("", c);
  end
  return m_by[labels];
endfunction : by

`endif // STD_PERF_COUNTER_SVH
