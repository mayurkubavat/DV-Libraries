//------------------------------------------------------------------------------
//
// CLASS: std_rv_cfg
//
// Parameterized <uvm_object> configuration bundle for <std_rv_agent>,
// <std_rv_source_driver>, <std_rv_sink_driver>, and <std_rv_monitor>.
//
// CONTRACT
//   * [rv.cfg_fields] Holds virtual interface `vif` (`virtual std_rv_if #(T)`),
//     structural `role` and `is_active`, source `bubble_mode` (`min_gap`,
//     `max_gap`), sink `ready_mode` (`ready_high_pct`, `stall_period`,
//     `stall_len`), protocol watchdog `max_stall_cycles`, `checks_en`, and
//     `ping_heartbeat_en`.
//   * [rv.cfg_helpers] Static constructors <create_source>, <create_sink>, and
//     <create_passive> return pre-populated role configurations bound to `vif`.
//
//------------------------------------------------------------------------------

`ifndef STD_RV_CFG_SVH
`define STD_RV_CFG_SVH

//------------------------------------------------------------------------------
// Class: std_rv_cfg
//
// Configuration object governing role, timing modes, and protocol checks for a
// parameterized ready/valid agent.
//------------------------------------------------------------------------------
class std_rv_cfg #(type T = logic [31:0]) extends uvm_object;

  `uvm_object_param_utils(std_rv_cfg #(T))

  typedef std_rv_cfg #(T) cfg_t;

  const static string type_name = "std_rv_cfg";

  virtual std_rv_if #(T)  vif;
  std_rv_role_e           role              = STD_RV_PASSIVE;
  uvm_active_passive_enum is_active         = UVM_ACTIVE;
  std_rv_bubble_mode_e    bubble_mode       = STD_RV_ZERO_GAP;
  std_rv_ready_mode_e     ready_mode        = STD_RV_ALWAYS_READY;
  int unsigned            min_gap           = 32'd0;
  int unsigned            max_gap           = 32'd3;
  int unsigned            ready_high_pct    = 32'd70;
  int unsigned            stall_period      = 32'd8;
  int unsigned            stall_len         = 32'd2;
  int unsigned            max_stall_cycles  = 32'd256;
  bit                     checks_en         = 1'b1;
  bit                     ping_heartbeat_en = 1'b0;

  // Function: new
  //
  // Creates a configuration object initialized to safe passive defaults.
  function new(string name = "std_rv_cfg");
    super.new(name);
  endfunction : new

  // Function: get_type_name
  //
  // Returns the canonical class type name `"std_rv_cfg"`.
  virtual function string get_type_name();
    return type_name;
  endfunction : get_type_name

  // Function: create_source
  //
  // Allocates an active `STD_RV_SOURCE` configuration bound to ~vif_h~.
  extern static function cfg_t create_source(
    string                 name,
    virtual std_rv_if #(T) vif_h
  );

  // Function: create_sink
  //
  // Allocates an active `STD_RV_SINK` configuration bound to ~vif_h~.
  extern static function cfg_t create_sink(
    string                 name,
    virtual std_rv_if #(T) vif_h
  );

  // Function: create_passive
  //
  // Allocates a passive `STD_RV_PASSIVE` configuration bound to ~vif_h~.
  extern static function cfg_t create_passive(
    string                 name,
    virtual std_rv_if #(T) vif_h
  );

  // Function: convert2string
  //
  // Formats role, active state, stimulus/ready modes, and check settings.
  extern virtual function string convert2string();

endclass : std_rv_cfg

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Allocates and initializes an active source configuration.
function std_rv_cfg::cfg_t std_rv_cfg::create_source(
  string                 name,
  virtual std_rv_if #(T) vif_h
);
  cfg_t cfg;
  cfg           = cfg_t::type_id::create(name);
  cfg.vif       = vif_h;
  cfg.role      = STD_RV_SOURCE;
  cfg.is_active = UVM_ACTIVE;
  return cfg;
endfunction : create_source

// Allocates and initializes an active sink configuration.
function std_rv_cfg::cfg_t std_rv_cfg::create_sink(
  string                 name,
  virtual std_rv_if #(T) vif_h
);
  cfg_t cfg;
  cfg           = cfg_t::type_id::create(name);
  cfg.vif       = vif_h;
  cfg.role      = STD_RV_SINK;
  cfg.is_active = UVM_ACTIVE;
  return cfg;
endfunction : create_sink

// Allocates and initializes a passive monitor-only configuration.
function std_rv_cfg::cfg_t std_rv_cfg::create_passive(
  string                 name,
  virtual std_rv_if #(T) vif_h
);
  cfg_t cfg;
  cfg           = cfg_t::type_id::create(name);
  cfg.vif       = vif_h;
  cfg.role      = STD_RV_PASSIVE;
  cfg.is_active = UVM_PASSIVE;
  return cfg;
endfunction : create_passive

// Formats configuration parameters as a single diagnostic line.
function string std_rv_cfg::convert2string();
  string mode_s;
  string knob_s;
  mode_s = $sformatf("role=%s is_active=%s bubble_mode=%s ready_mode=%s",
    role.name(), is_active.name(), bubble_mode.name(), ready_mode.name());
  knob_s = $sformatf("gap=[%0d..%0d] ready_pct=%0d stall=%0d/%0d max_stall=%0d checks=%0b hb=%0b",
    min_gap, max_gap, ready_high_pct, stall_period, stall_len,
    max_stall_cycles, checks_en, ping_heartbeat_en);
  return {mode_s, " ", knob_s};
endfunction : convert2string

`endif // STD_RV_CFG_SVH
