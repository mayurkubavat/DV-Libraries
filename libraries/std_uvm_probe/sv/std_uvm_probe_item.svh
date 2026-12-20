//------------------------------------------------------------------------------
//
// CLASS: std_uvm_probe_item
//
// Parameterized <uvm_sequence_item> broadcast on <std_uvm_probe::ap> whenever a
// monitored RTL signal transitions out of reset while publishing is enabled.
//
// CONTRACT
//   * [item.fields] Carries `path`, `cycle`, `prev_val`, and `cur_val` for a
//     single synchronous post-baseline transition.
//   * [item.uvm] Implements `do_copy`, `do_compare`, and `convert2string`
//     without `uvm_field_*` macros so scoreboards and subscribers can clone,
//     compare, and log probe transitions directly.
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_PROBE_ITEM_SVH
`define STD_UVM_PROBE_ITEM_SVH

//------------------------------------------------------------------------------
// Class: std_uvm_probe_item
//
// Typed UVM sequence item representing one sampled RTL signal transition.
//------------------------------------------------------------------------------
class std_uvm_probe_item #(type T = logic) extends uvm_sequence_item;

  `uvm_object_param_utils(std_uvm_probe_item #(T))

  string           path     = "";
  longint unsigned cycle    = 64'd0;
  T                prev_val;
  T                cur_val;

  // Function: new
  //
  // Creates a new probe transition item named ~name~.
  extern function new(string name = "std_uvm_probe_item");

  // Function: do_copy
  //
  // Copies `path`, `cycle`, `prev_val`, and `cur_val` from ~rhs~.
  extern virtual function void do_copy(uvm_object rhs);

  // Function: do_compare
  //
  // Compares `path`, `cycle`, `prev_val`, and `cur_val` against ~rhs~.
  extern virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);

  // Function: convert2string
  //
  // Formats this transition item as a concise diagnostic string.
  extern virtual function string convert2string();

endclass : std_uvm_probe_item

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes item fields to deterministic defaults.
function std_uvm_probe_item::new(string name = "std_uvm_probe_item");
  T init_v;
  super.new(name);
  prev_val = init_v;
  cur_val  = init_v;
endfunction : new

// Deep-copies rhs fields into this item.
function void std_uvm_probe_item::do_copy(uvm_object rhs);
  std_uvm_probe_item #(T) rhs_t;
  super.do_copy(rhs);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    uvm_report_error("STD_UVM_PROBE", "do_copy cast failed", UVM_NONE);
    return;
  end
  path     = rhs_t.path;
  cycle    = rhs_t.cycle;
  prev_val = rhs_t.prev_val;
  cur_val  = rhs_t.cur_val;
endfunction : do_copy

// Compares transition fields for equality.
function bit std_uvm_probe_item::do_compare(
  uvm_object   rhs,
  uvm_comparer comparer
);
  std_uvm_probe_item #(T) rhs_t;
  bit                     ok;
  ok = super.do_compare(rhs, comparer);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    return 1'b0;
  end
  return ok &&
         (path == rhs_t.path) &&
         (cycle == rhs_t.cycle) &&
         (prev_val === rhs_t.prev_val) &&
         (cur_val === rhs_t.cur_val);
endfunction : do_compare

// Formats path, cycle, previous value, and current value.
function string std_uvm_probe_item::convert2string();
  return $sformatf("path=%s cycle=%0d prev='h%0h cur='h%0h",
    path, cycle, prev_val, cur_val);
endfunction : convert2string

`endif // STD_UVM_PROBE_ITEM_SVH
