//------------------------------------------------------------------------------
//
// CLASS: std_uvm_probe_base
//
// Type-erased base class for all bound <std_uvm_probe #(T)> instances, storing
// hierarchical path metadata, enable/publish flags, and synchronous telemetry
// counters without touching UVM singletons during time-0 static initialization.
//
// CONTRACT
//   * [base.meta] Exposes immutable `get_path()`, `get_width()`, and
//     `get_type_label()` captured when the bound interface registers.
//   * [base.telemetry] Tracks `get_cycle()`, `get_sample_count()`,
//     `get_change_count()`, `get_reset_count()`, and `get_x_count()`.
//   * [base.ctrl] Supports per-probe `set_enabled()` and
//     `set_publish_enabled()` controls plus `clear_stats()` reset.
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_PROBE_BASE_SVH
`define STD_UVM_PROBE_BASE_SVH

//------------------------------------------------------------------------------
// Class: std_uvm_probe_base
//
// Abstract unparameterized base handle stored in <std_uvm_probe_registry>.
//------------------------------------------------------------------------------
virtual class std_uvm_probe_base;

  protected string           m_path            = "";
  protected int unsigned     m_width           = 32'd1;
  protected string           m_type_label      = "";
  protected bit              m_enabled         = 1'b1;
  protected bit              m_publish_enabled = 1'b0;
  protected bit              m_timed_out       = 1'b0;
  protected longint unsigned m_cycle           = 64'd0;
  protected longint unsigned m_sample_count    = 64'd0;
  protected longint unsigned m_change_count    = 64'd0;
  protected longint unsigned m_reset_count     = 64'd0;
  protected longint unsigned m_x_count         = 64'd0;

  // Function: new
  //
  // Initializes base metadata for ~path~, ~width~, and optional ~type_label~.
  extern function new(string path, int unsigned width, string type_label = "");

  // Function: get_path
  //
  // Returns the hierarchical instance path of this bound probe.
  extern function string get_path();

  // Function: get_width
  //
  // Returns the bit width `$bits(T)` of the probed signal.
  extern function int unsigned get_width();

  // Function: get_type_label
  //
  // Returns the optional human-readable type label configured on the probe.
  extern function string get_type_label();

  // Function: set_enabled
  //
  // Enables or disables synchronous sampling on this probe.
  extern function void set_enabled(bit en);

  // Function: is_enabled
  //
  // Returns `1` when synchronous sampling is active on this probe.
  extern function bit is_enabled();

  // Function: set_publish_enabled
  //
  // Enables or disables broadcasting <std_uvm_probe_item #(T)> items on `ap`.
  extern virtual function void set_publish_enabled(bit en);

  // Function: is_publish_enabled
  //
  // Returns `1` when analysis-port broadcasting is enabled.
  extern function bit is_publish_enabled();

  // Function: timed_out
  //
  // Returns `1` if the most recent bounded wait on this probe timed out.
  extern function bit timed_out();

  // Function: get_cycle
  //
  // Returns total `@(posedge clk)` edges observed since time 0.
  extern function longint unsigned get_cycle();

  // Function: get_sample_count
  //
  // Returns total post-reset active edges sampled while enabled.
  extern function longint unsigned get_sample_count();

  // Function: get_change_count
  //
  // Returns total post-baseline signal transitions observed.
  extern function longint unsigned get_change_count();

  // Function: get_reset_count
  //
  // Returns total active-low reset episodes observed.
  extern function longint unsigned get_reset_count();

  // Function: get_x_count
  //
  // Returns total active post-reset clock edges where `sig` contained X/Z bits.
  extern function longint unsigned get_x_count();

  // Function: clear_stats
  //
  // Resets sample, change, reset, and X counters without altering signal state.
  extern virtual function void clear_stats();

  // Function: is_in_reset
  //
  // Returns `1` when the probed interface's `rst_n` input is asserted low.
  pure virtual function bit is_in_reset();

  // Function: has_unknown
  //
  // Returns `1` when the live probed signal currently contains any X or Z bit.
  pure virtual function bit has_unknown();

  // Function: format_value
  //
  // Returns a formatted string representation of the current live signal value.
  pure virtual function string format_value();

endclass : std_uvm_probe_base

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes probe path, width, and type label.
function std_uvm_probe_base::new(
  string       path,
  int unsigned width,
  string       type_label = ""
);
  m_path       = path;
  m_width      = width;
  m_type_label = type_label;
endfunction : new

// Returns hierarchical path.
function string std_uvm_probe_base::get_path();
  return m_path;
endfunction : get_path

// Returns probed signal width in bits.
function int unsigned std_uvm_probe_base::get_width();
  return m_width;
endfunction : get_width

// Returns configured type label.
function string std_uvm_probe_base::get_type_label();
  return m_type_label;
endfunction : get_type_label

// Updates sampling enable flag.
function void std_uvm_probe_base::set_enabled(bit en);
  m_enabled = en;
endfunction : set_enabled

// Returns sampling enable flag.
function bit std_uvm_probe_base::is_enabled();
  return m_enabled;
endfunction : is_enabled

// Updates transition publishing flag.
function void std_uvm_probe_base::set_publish_enabled(bit en);
  m_publish_enabled = en;
endfunction : set_publish_enabled

// Returns transition publishing flag.
function bit std_uvm_probe_base::is_publish_enabled();
  return m_publish_enabled;
endfunction : is_publish_enabled

// Returns timeout status from the latest bounded wait.
function bit std_uvm_probe_base::timed_out();
  return m_timed_out;
endfunction : timed_out

// Returns total clock cycles observed.
function longint unsigned std_uvm_probe_base::get_cycle();
  return m_cycle;
endfunction : get_cycle

// Returns total active post-reset samples.
function longint unsigned std_uvm_probe_base::get_sample_count();
  return m_sample_count;
endfunction : get_sample_count

// Returns total post-baseline transitions.
function longint unsigned std_uvm_probe_base::get_change_count();
  return m_change_count;
endfunction : get_change_count

// Returns total active-low reset episodes.
function longint unsigned std_uvm_probe_base::get_reset_count();
  return m_reset_count;
endfunction : get_reset_count

// Returns total post-reset unknown-value cycles.
function longint unsigned std_uvm_probe_base::get_x_count();
  return m_x_count;
endfunction : get_x_count

// Clears telemetry counters on this probe.
function void std_uvm_probe_base::clear_stats();
  m_sample_count = 64'd0;
  m_change_count = 64'd0;
  m_reset_count  = 64'd0;
  m_x_count      = 64'd0;
  m_timed_out    = 1'b0;
endfunction : clear_stats

`endif // STD_UVM_PROBE_BASE_SVH
