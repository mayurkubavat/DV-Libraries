//------------------------------------------------------------------------------
//
// FILE: uvm_macros.svh
//
// Minimal UVM macro stubs for parsing and linting pattern catalog examples.
// API names follow IEEE 1800.2 / UVM 1.2.
//
//------------------------------------------------------------------------------

`ifndef UVM_MACROS_SVH
`define UVM_MACROS_SVH

`define uvm_object_utils(T) \
  typedef uvm_object_registry#(T) type_id; \
  static function type_id get_type(); return null; endfunction : get_type

`define uvm_component_utils(T) \
  typedef uvm_component_registry#(T) type_id; \
  static function type_id get_type(); return null; endfunction : get_type

`define uvm_object_param_utils(T) \
  typedef uvm_object_registry#(T) type_id; \
  static function type_id get_type(); return null; endfunction : get_type

`define uvm_component_param_utils(T) \
  typedef uvm_component_registry#(T) type_id; \
  static function type_id get_type(); return null; endfunction : get_type

`define uvm_info(ID, MSG, V) \
  $display("UVM_INFO [%s] %s", ID, MSG);

`define uvm_warning(ID, MSG) \
  $display("UVM_WARNING [%s] %s", ID, MSG);

`define uvm_error(ID, MSG) \
  $error("UVM_ERROR [%s] %s", ID, MSG);

`define uvm_fatal(ID, MSG) \
  $fatal(1, "UVM_FATAL [%s] %s", ID, MSG);

`endif // UVM_MACROS_SVH
