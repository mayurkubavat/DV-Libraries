//------------------------------------------------------------------------------
//
// CLASS: std_uvm_probe_registry
//
// Global static registry indexing every bound <std_uvm_probe_base> by its
// hierarchical instance path and providing wildcard lookup, bulk enable
// control, EOT unknown-value verification, and UVM summary reporting.
//
// CONTRACT
//   * [reg.unique] <add> registers each unique hierarchical path once and
//     reports `STD_UVM_PROBE` error if a duplicate path is registered.
//   * [reg.find] <find_base>, <get_base>, and <count> match paths using
//     <std_uvm_probe_glob> in deterministic lexicographical path order.
//   * [reg.eot] <check_no_x> verifies that every matching enabled probe has
//     `get_x_count() == 0` and `!has_unknown()`, reporting `STD_UVM_PROBE_X`
//     on violation.
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_PROBE_REGISTRY_SVH
`define STD_UVM_PROBE_REGISTRY_SVH

//------------------------------------------------------------------------------
// Class: std_uvm_probe_registry
//
// Static directory of all bound <std_uvm_probe_base> instances in simulation.
//------------------------------------------------------------------------------
class std_uvm_probe_registry;

  // uvmcheck:waive-next-line SV-PRF-006
  protected static std_uvm_probe_base m_probes[string];

  // Function: add
  //
  // Registers ~probe~ under ~path~. Safe to call during time-0 static init.
  extern static function bit add(string path, std_uvm_probe_base probe);

  // Function: find_base
  //
  // Populates ~out~ with all registered probes matching ~glob~, sorted by path.
  extern static function void find_base(string glob, ref std_uvm_probe_base out[$]);

  // Function: count
  //
  // Returns the number of registered probes whose path matches ~glob~.
  extern static function int unsigned count(string glob = "*");

  // Function: get_base
  //
  // Returns the unique <std_uvm_probe_base> matching ~glob~, or `null` (with a
  // `STD_UVM_PROBE` `UVM_ERROR`) when zero or multiple probes match.
  extern static function std_uvm_probe_base get_base(string glob);

  // Function: paths
  //
  // Populates ~out~ with all registered probe paths in sorted order.
  extern static function void paths(ref string out[$]);

  // Function: set_enabled
  //
  // Sets `set_enabled(en)` on every registered probe matching ~glob~ and
  // returns the number of updated probes.
  extern static function int unsigned set_enabled(string glob, bit en);

  // Function: check_no_x
  //
  // Verifies zero sampled or live X/Z values across all enabled probes matching
  // ~glob~, returning `1` when clean and reporting `STD_UVM_PROBE_X` otherwise.
  extern static function bit check_no_x(string glob = "*");

  // Function: report
  //
  // Logs a formatted UVM summary table of all probes matching ~glob~.
  extern static function void report(
    string        glob = "*",
    uvm_verbosity verb = UVM_LOW
  );

endclass : std_uvm_probe_registry

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Registers probe under path without touching UVM singletons on happy path.
function bit std_uvm_probe_registry::add(string path, std_uvm_probe_base probe);
  if (probe == null) begin
    return 1'b0;
  end
  if (m_probes.exists(path)) begin
    uvm_report_error("STD_UVM_PROBE",
      $sformatf("Duplicate probe path registration '%s'", path), UVM_NONE);
    return 1'b0;
  end
  m_probes[path] = probe;
  return 1'b1;
endfunction : add

// Collects all registered probes matching glob in associative sorted order.
function void std_uvm_probe_registry::find_base(
  string                 glob,
  ref std_uvm_probe_base out[$]
);
  out.delete();
  foreach (m_probes[k]) begin
    if (std_uvm_probe_glob(glob, k)) begin
      out.push_back(m_probes[k]);
    end
  end
endfunction : find_base

// Counts registered probes matching glob.
function int unsigned std_uvm_probe_registry::count(string glob = "*");
  int unsigned n = 32'd0;
  foreach (m_probes[k]) begin
    if (std_uvm_probe_glob(glob, k)) begin
      n++;
    end
  end
  return n;
endfunction : count

// Resolves a single unambiguous probe matching glob.
function std_uvm_probe_base std_uvm_probe_registry::get_base(string glob);
  std_uvm_probe_base q[$];
  find_base(glob, q);
  if (q.size() == 1) begin
    return q[0];
  end
  if (q.size() == 0) begin
    string       known_s = "";
    int unsigned shown   = 32'd0;
    foreach (m_probes[k]) begin
      if (shown < 32'd4) begin
        known_s = (known_s == "") ? k : {known_s, ", ", k};
        shown++;
      end
    end
    uvm_report_error("STD_UVM_PROBE",
      $sformatf("No registered probe matches '%s' (registered: [%s])", glob, known_s),
      UVM_NONE);
    return null;
  end
  uvm_report_error("STD_UVM_PROBE",
    $sformatf("Ambiguous probe glob '%s' matched %0d probes (%s, %s, ...)",
      glob, q.size(), q[0].get_path(), q[1].get_path()),
    UVM_NONE);
  return null;
endfunction : get_base

// Lists all registered paths.
function void std_uvm_probe_registry::paths(ref string out[$]);
  out.delete();
  foreach (m_probes[k]) begin
    out.push_back(k);
  end
endfunction : paths

// Bulk-updates enable state for matching probes.
function int unsigned std_uvm_probe_registry::set_enabled(string glob, bit en);
  std_uvm_probe_base q[$];
  find_base(glob, q);
  foreach (q[i]) begin
    q[i].set_enabled(en);
  end
  return q.size();
endfunction : set_enabled

// Checks that matching enabled probes observed zero X/Z samples.
function bit std_uvm_probe_registry::check_no_x(string glob = "*");
  std_uvm_probe_base q[$];
  bit                ok = 1'b1;
  find_base(glob, q);
  foreach (q[i]) begin
    if (q[i].is_enabled()) begin
      if ((q[i].get_x_count() > 64'd0) || (!q[i].is_in_reset() && q[i].has_unknown())) begin
        ok = 1'b0;
        uvm_report_error("STD_UVM_PROBE_X",
          $sformatf("Probe '%s' observed X/Z state (x_count=%0d, live=%s)",
            q[i].get_path(), q[i].get_x_count(), q[i].format_value()),
          UVM_NONE);
      end
    end
  end
  return ok;
endfunction : check_no_x

// Prints a summary of matching probes through UVM reporting.
function void std_uvm_probe_registry::report(
  string        glob = "*",
  uvm_verbosity verb = UVM_LOW
);
  std_uvm_probe_base q[$];
  find_base(glob, q);
  uvm_report_info("STD_UVM_PROBE",
    $sformatf("Probe Summary (%0d matching '%s') [Path | Width | Cycles | Changes | Resets | X | Value]",
      q.size(), glob),
    verb);
  foreach (q[i]) begin
    uvm_report_info("STD_UVM_PROBE",
      $sformatf("  %-40s | w=%-4d | cyc=%-8d | chg=%-8d | rst=%-4d | x=%-4d | val=%s",
        q[i].get_path(), q[i].get_width(), q[i].get_cycle(),
        q[i].get_change_count(), q[i].get_reset_count(),
        q[i].get_x_count(), q[i].format_value()),
      verb);
  end
endfunction : report

`endif // STD_UVM_PROBE_REGISTRY_SVH
