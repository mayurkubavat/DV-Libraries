//------------------------------------------------------------------------------
// CLASS: std_perf_bins
//
// Mutually exclusive named-bucket classification metric (cycle states,
// top-down pipeline slots, cache hit/miss outcomes).
//
// Example:
//| std_perf_bins cyc_mix = new("soc.axi.cycles", "idle,xfer,stall,starve");
//| cyc_mix.inc(1);
//
// CONTRACT:
//   * [bins.names] ~csv_names~ must contain unique, non-empty names excluding
//     ~"total"~ and characters ~. { } = <space>~.
//   * [bins.count] Exposes ~"<bin>"~, ~"frac.<bin>"~, and ~"total"~ statistics.
//   * [bins.index] Out-of-range indices or unknown bin names report an error.
//------------------------------------------------------------------------------
`ifndef STD_PERF_BINS_SVH
`define STD_PERF_BINS_SVH

// Named classification bins metric handle.
class std_perf_bins extends std_perf_metric;

  protected std_perf_bins m_by[string];
  string                  names[$];
  local string            m_csv;

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Create a bins metric with comma-separated bin names ~csv_names~.
  //----------------------------------------------------------------------------
  extern function new(string name, string csv_names, chandle wrap = null);

  //----------------------------------------------------------------------------
  // Function: by
  //
  // Return or create the labelled child bins metric for ~labels~.
  //----------------------------------------------------------------------------
  extern function std_perf_bins by(string labels);

  //----------------------------------------------------------------------------
  // Function: index
  //
  // Return 0-based index of ~bin~, or ~-1~ (reporting an error) if not found.
  //----------------------------------------------------------------------------
  extern function int index(string bin);

  //----------------------------------------------------------------------------
  // Function: inc
  //
  // Increment bin ~idx~ by 1.
  //----------------------------------------------------------------------------
  function void inc(int idx);
    if (m_idx_ok(idx)) begin
      std_perf_bins_inc(m_h, idx);
    end
  endfunction : inc

  //----------------------------------------------------------------------------
  // Function: add
  //
  // Add ~n~ counts to bin ~idx~.
  //----------------------------------------------------------------------------
  function void add(int idx, longint n);
    if (m_idx_ok(idx)) begin
      std_perf_bins_add(m_h, idx, n);
    end
  endfunction : add

  //----------------------------------------------------------------------------
  // Function: inc_name
  //
  // Increment named bin ~bin~ by 1.
  //----------------------------------------------------------------------------
  extern function void inc_name(string bin);

  //----------------------------------------------------------------------------
  // Function: frac
  //
  // Return ~count(bin) / total()~ (~0.0~ when empty).
  //----------------------------------------------------------------------------
  function real frac(string bin);
    return stat({"frac.", bin});
  endfunction : frac

  //----------------------------------------------------------------------------
  // Function: count
  //
  // Return raw count in ~bin~.
  //----------------------------------------------------------------------------
  function longint count(string bin);
    return longint'(stat(bin));
  endfunction : count

  //----------------------------------------------------------------------------
  // Function: total
  //
  // Return sum of counts across all bins.
  //----------------------------------------------------------------------------
  function longint total();
    return longint'(stat("total"));
  endfunction : total

  extern local function bit m_idx_ok(int idx);

endclass : std_perf_bins

// Implementation of std_perf_bins::new.
function std_perf_bins::new(string name, string csv_names, chandle wrap = null);
  super.new();
  begin
    int s = 0;
    if (wrap != null) begin
      adopt(wrap);
    end else begin
      bind_handle(name, std_perf_bins_new(name, csv_names));
    end
    for (int i = 0; i <= csv_names.len(); i++) begin
      if (i == csv_names.len() || csv_names.substr(i, i) == ",") begin
        int a = s;
        int b = i - 1;
        while (a <= b && csv_names.substr(a, a) == " ") begin
          a++;
        end
        while (b >= a && csv_names.substr(b, b) == " ") begin
          b--;
        end
        names.push_back((a <= b) ? csv_names.substr(a, b) : "");
        s = i + 1;
      end
    end
  end
  m_csv = csv_names;
endfunction : new

// Implementation of std_perf_bins::inc_name.
function void std_perf_bins::inc_name(string bin);
  int i = index(bin);
  if (i >= 0) begin
    inc(i);
  end
endfunction : inc_name

// Implementation of std_perf_bins::by.
function std_perf_bins std_perf_bins::by(string labels);
  if (!m_by.exists(labels)) begin
    chandle c = child_h(labels);
    if (c == null) begin
      return this;
    end
    m_by[labels] = new("", m_csv, c);
  end
  return m_by[labels];
endfunction : by

// Implementation of std_perf_bins::index.
function int std_perf_bins::index(string bin);
  foreach (names[i]) begin
    if (names[i] == bin) begin
      return i;
    end
  end
  std_perf_msg::error("STD_PERF", $sformatf("%s has no bin '%s'", m_name, bin));
  return -1;
endfunction : index

// Implementation of std_perf_bins::m_idx_ok.
function bit std_perf_bins::m_idx_ok(int idx);
  if (idx >= 0 && idx < names.size()) begin
    return 1'b1;
  end
  std_perf_msg::error("STD_PERF", $sformatf("%s: bin index %0d is not in 0..%0d", m_name, idx, names.size() - 1));
  return 1'b0;
endfunction : m_idx_ok

`endif // STD_PERF_BINS_SVH
