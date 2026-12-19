//------------------------------------------------------------------------------
//
// CLASS: std_fifo_item
//
// Parameterized <uvm_sequence_item> carrying typed `data` (`T`), acceptance
// cycle timestamps (`push_cycle`, `pop_cycle`), observed storage latency
// (`residency_cycles`), and cut-through empty-bypass flag (`was_bypass`).
//
// CONTRACT
//   * [fifo.item_fields] Carries `data`, `push_cycle`, `pop_cycle`,
//     `residency_cycles`, and `was_bypass` for integral or packed-struct `T`.
//   * [fifo.item_uvm] Implements `do_copy`, `do_compare`, and `convert2string`
//     without `uvm_field_*` macros; `do_compare` checks four-state `data`
//     equality (`===`) while ignoring cycle and bypass metadata.
//
//------------------------------------------------------------------------------

`ifndef STD_FIFO_ITEM_SVH
`define STD_FIFO_ITEM_SVH

//------------------------------------------------------------------------------
// Class: std_fifo_item
//
// Typed UVM sequence and analysis item representing one popped FIFO word.
//------------------------------------------------------------------------------
class std_fifo_item #(type T = logic [31:0]) extends uvm_sequence_item;

  `uvm_object_param_utils(std_fifo_item #(T))

  typedef T value_t;

  const static string type_name = "std_fifo_item";

  T                data;
  longint unsigned push_cycle       = 64'd0;
  longint unsigned pop_cycle        = 64'd0;
  int unsigned     residency_cycles = 32'd0;
  bit              was_bypass       = 1'b0;

  // Function: new
  //
  // Creates a new FIFO sequence item named ~name~.
  extern function new(string name = "std_fifo_item");

  // Function: get_type_name
  //
  // Returns the canonical class type name `"std_fifo_item"`.
  virtual function string get_type_name();
    return type_name;
  endfunction : get_type_name

  // Function: do_copy
  //
  // Deep-copies `data`, `push_cycle`, `pop_cycle`, `residency_cycles`, and
  // `was_bypass` from ~rhs~.
  extern virtual function void do_copy(uvm_object rhs);

  // Function: do_compare
  //
  // Compares `data` against ~rhs~ using four-state equality (`===`), ignoring
  // timing and bypass metadata.
  extern virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);

  // Function: convert2string
  //
  // Formats `data`, `push_cycle`, `pop_cycle`, `residency_cycles`, and
  // `was_bypass` as a concise diagnostic string.
  extern virtual function string convert2string();

endclass : std_fifo_item

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes data, timestamps, residency, and bypass status to defaults.
function std_fifo_item::new(string name = "std_fifo_item");
  value_t init_v;
  super.new(name);
  data             = init_v;
  push_cycle       = 64'd0;
  pop_cycle        = 64'd0;
  residency_cycles = 32'd0;
  was_bypass       = 1'b0;
endfunction : new

// Copies payload data and FIFO residency metadata from rhs into this item.
function void std_fifo_item::do_copy(uvm_object rhs);
  std_fifo_item #(T) rhs_t;
  super.do_copy(rhs);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    uvm_report_error("STD_FIFO_ITEM", "do_copy cast failed", UVM_NONE);
    return;
  end
  data             = rhs_t.data;
  push_cycle       = rhs_t.push_cycle;
  pop_cycle        = rhs_t.pop_cycle;
  residency_cycles = rhs_t.residency_cycles;
  was_bypass       = rhs_t.was_bypass;
endfunction : do_copy

// Compares four-state data equality between two std_fifo_item instances.
function bit std_fifo_item::do_compare(
  uvm_object   rhs,
  uvm_comparer comparer
);
  std_fifo_item #(T) rhs_t;
  bit                ok;
  ok = super.do_compare(rhs, comparer);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    return 1'b0;
  end
  return ok && (data === rhs_t.data);
endfunction : do_compare

// Formats item payload, push/pop cycles, residency, and bypass flag.
function string std_fifo_item::convert2string();
  return $sformatf("data='h%0h push_cycle=%0d pop_cycle=%0d residency_cycles=%0d was_bypass=%0b",
    data, push_cycle, pop_cycle, residency_cycles, was_bypass);
endfunction : convert2string

`endif // STD_FIFO_ITEM_SVH
