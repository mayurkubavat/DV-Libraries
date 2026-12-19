//------------------------------------------------------------------------------
//
// CLASS: std_rv_item
//
// Parameterized <uvm_sequence_item> carrying typed `payload` (`T`), stimulus
// bubble count (`pre_bubbles`), observed backpressure stall duration
// (`stall_cycles`), and acceptance clock cycle (`accept_cycle`).
//
// CONTRACT
//   * [rv.item_fields] Carries `payload`, `pre_bubbles`, `stall_cycles`, and
//     `accept_cycle` for arbitrary integral or packed-struct types `T`.
//   * [rv.item_uvm] Implements `do_copy`, `do_compare`, and `convert2string`
//     without `uvm_field_*` macros; `do_compare` checks four-state `payload`
//     equality (`===`) so monitored upstream and downstream items compare
//     directly across buffered pipeline stages.
//
//------------------------------------------------------------------------------

`ifndef STD_RV_ITEM_SVH
`define STD_RV_ITEM_SVH

//------------------------------------------------------------------------------
// Class: std_rv_item
//
// Typed UVM sequence and analysis item representing one ready/valid beat.
//------------------------------------------------------------------------------
class std_rv_item #(type T = logic [31:0]) extends uvm_sequence_item;

  `uvm_object_param_utils(std_rv_item #(T))

  typedef T value_t;

  const static string type_name = "std_rv_item";

  T                payload;
  int unsigned     pre_bubbles  = 32'd0;
  int unsigned     stall_cycles = 32'd0;
  longint unsigned accept_cycle = 64'd0;

  // Function: new
  //
  // Creates a new ready/valid sequence item named ~name~.
  extern function new(string name = "std_rv_item");

  // Function: get_type_name
  //
  // Returns the canonical class type name `"std_rv_item"`.
  virtual function string get_type_name();
    return type_name;
  endfunction : get_type_name

  // Function: do_copy
  //
  // Deep-copies `payload`, `pre_bubbles`, `stall_cycles`, and `accept_cycle`
  // from ~rhs~.
  extern virtual function void do_copy(uvm_object rhs);

  // Function: do_compare
  //
  // Compares `payload` against ~rhs~ using four-state equality (`===`),
  // ignoring timing metadata (`pre_bubbles`, `stall_cycles`, `accept_cycle`).
  extern virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);

  // Function: convert2string
  //
  // Formats `payload`, `pre_bubbles`, `stall_cycles`, and `accept_cycle` as a
  // concise diagnostic string.
  extern virtual function string convert2string();

endclass : std_rv_item

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes payload and timing metadata to deterministic defaults.
function std_rv_item::new(string name = "std_rv_item");
  T init_v;
  super.new(name);
  payload      = init_v;
  pre_bubbles  = 32'd0;
  stall_cycles = 32'd0;
  accept_cycle = 64'd0;
endfunction : new

// Copies payload and cycle metadata from rhs into this item.
function void std_rv_item::do_copy(uvm_object rhs);
  std_rv_item #(T) rhs_t;
  super.do_copy(rhs);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    uvm_report_error("STD_RV_ITEM", "do_copy cast failed", UVM_NONE);
    return;
  end
  payload      = rhs_t.payload;
  pre_bubbles  = rhs_t.pre_bubbles;
  stall_cycles = rhs_t.stall_cycles;
  accept_cycle = rhs_t.accept_cycle;
endfunction : do_copy

// Compares four-state payload equality across pipeline stages.
function bit std_rv_item::do_compare(
  uvm_object   rhs,
  uvm_comparer comparer
);
  std_rv_item #(T) rhs_t;
  bit              ok;
  ok = super.do_compare(rhs, comparer);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    return 1'b0;
  end
  return ok && (payload === rhs_t.payload);
endfunction : do_compare

// Formats item payload and handshake timing metadata.
function string std_rv_item::convert2string();
  return $sformatf("payload='h%0h pre_bubbles=%0d stall_cycles=%0d accept_cycle=%0d",
    payload, pre_bubbles, stall_cycles, accept_cycle);
endfunction : convert2string

`endif // STD_RV_ITEM_SVH
