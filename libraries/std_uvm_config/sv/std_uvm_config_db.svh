//------------------------------------------------------------------------------
//
// CLASS: std_uvm_config_db #(T)
//
// Typed wrapper over <uvm_config_db> that registers looked-up targets with
// <std_uvm_config> and fails fast on missing mandatory configuration handles.
//
// CONTRACT
//   * [cfg.db] get(cntxt, inst_name, field_name) registers the target scope
//     and field with std_uvm_config, reads via uvm_config_db#(T)::get, and emits
//     STD_CFG_DB fatal if absent or null. get_opt returns dflt when absent.
//
// Example:
//| axi_env_cfg cfg = std_uvm_config_db#(axi_env_cfg)::get(this);
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_CONFIG_DB_SVH
`define STD_UVM_CONFIG_DB_SVH

//------------------------------------------------------------------------------
// Class: std_uvm_config_db
//
// Parameterized configuration handle lookup/set helper over <uvm_config_db>.
//------------------------------------------------------------------------------
class std_uvm_config_db #(type T = uvm_object);

  // Function: get
  //
  // Retrieves configuration value ~field_name~ at ~(cntxt, inst_name)~ via
  // <uvm_config_db>, emitting ~STD_CFG_DB~ fatal if missing.
  extern static function T get(
    uvm_component cntxt,
    string        inst_name  = "",
    string        field_name = "cfg"
  );

  // Function: get_opt
  //
  // Retrieves optional configuration value ~field_name~ at ~(cntxt, inst_name)~
  // via <uvm_config_db>, returning ~dflt~ if absent.
  extern static function T get_opt(
    uvm_component cntxt,
    string        inst_name  = "",
    string        field_name = "cfg",
    T             dflt       = null
  );

  // Function: set
  //
  // Publishes ~val~ under ~(cntxt, inst_name, field_name)~ via <uvm_config_db>.
  extern static function void set(
    uvm_component cntxt,
    string        inst_name,
    string        field_name,
    T             val
  );

  extern static protected function string m_scope_str(
    uvm_component cntxt,
    string        inst_name
  );

endclass : std_uvm_config_db

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Formats full lookup scope from cntxt and inst_name.
function string std_uvm_config_db::m_scope_str(
  uvm_component cntxt,
  string        inst_name
);
  string base_s;
  base_s = (cntxt != null) ? cntxt.get_full_name() : "";
  if (inst_name == "") begin
    return base_s;
  end
  return (base_s != "") ? {base_s, ".", inst_name} : inst_name;
endfunction : m_scope_str

// Fetches mandatory config entry or terminates with STD_CFG_DB fatal.
function std_uvm_config_db::T std_uvm_config_db::get(
  uvm_component cntxt,
  string        inst_name  = "",
  string        field_name = "cfg"
);
  T      val;
  string target_s;

  target_s = m_scope_str(cntxt, inst_name);
  std_uvm_config::register_field(target_s, field_name);
  if (!uvm_config_db#(T)::get(cntxt, inst_name, field_name, val)) begin
    uvm_report_fatal("STD_CFG_DB",
      $sformatf("Missing required config '%s' at scope '%s'", field_name, target_s),
      UVM_NONE);
  end
  return val;
endfunction : get

// Fetches optional config entry, returning dflt when absent.
function std_uvm_config_db::T std_uvm_config_db::get_opt(
  uvm_component cntxt,
  string        inst_name  = "",
  string        field_name = "cfg",
  T             dflt       = null
);
  T      val;
  string target_s;

  target_s = m_scope_str(cntxt, inst_name);
  std_uvm_config::register_field(target_s, field_name);
  if (!uvm_config_db#(T)::get(cntxt, inst_name, field_name, val)) begin
    return dflt;
  end
  return val;
endfunction : get_opt

// Sets config entry via uvm_config_db#(T)::set.
function void std_uvm_config_db::set(
  uvm_component cntxt,
  string        inst_name,
  string        field_name,
  T             val
);
  uvm_config_db#(T)::set(cntxt, inst_name, field_name, val);
endfunction : set

`endif // STD_UVM_CONFIG_DB_SVH
