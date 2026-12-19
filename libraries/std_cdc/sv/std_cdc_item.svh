//------------------------------------------------------------------------------
//
// CLASS: std_cdc_item
//
// Parameterized <uvm_sequence_item> carrying `W`-bit crossed `data`, source
// launch timestamp (`launch_time_ns`), destination capture timestamp
// (`capture_time_ns`), and observed source hold duration (`src_hold_cycles`).
//
// CONTRACT
//   * [item.fields] Records `W`-bit `data`, `launch_time_ns`,
//     `capture_time_ns`, and `src_hold_cycles` for one monitored CDC crossing.
//   * [item.uvm] Implements `do_copy`, `do_compare`, and `convert2string`
//     directly with zero `uvm_field_*` macros; `do_compare` checks four-state
//     `data` equality (`===`) while ignoring crossing latency metadata.
//
//------------------------------------------------------------------------------

`ifndef STD_CDC_ITEM_SVH
`define STD_CDC_ITEM_SVH

//------------------------------------------------------------------------------
// Class: std_cdc_item
//
// Parameterized CDC transaction item broadcast by <std_cdc_mcp_monitor> and
// <std_cdc_sync_monitor>.
//------------------------------------------------------------------------------
class std_cdc_item #(int unsigned W = 32'd32) extends uvm_sequence_item;

  `uvm_object_param_utils(std_cdc_item #(W))

  const static string type_name = "std_cdc_item";

  logic [W-1:0] data            = '0;
  realtime      launch_time_ns  = 0.0;
  realtime      capture_time_ns = 0.0;
  int unsigned  src_hold_cycles = 32'd0;

  // Function: new
  //
  // Creates a CDC transaction item named ~name~ with zeroed defaults.
  extern function new(string name = "std_cdc_item");

  // Function: get_type_name
  //
  // Returns the canonical class type name `"std_cdc_item"`.
  virtual function string get_type_name();
    return type_name;
  endfunction : get_type_name

  // Function: do_copy
  //
  // Copies `data`, `launch_time_ns`, `capture_time_ns`, and `src_hold_cycles`
  // from ~rhs~.
  extern virtual function void do_copy(uvm_object rhs);

  // Function: do_compare
  //
  // Compares `data` against ~rhs~ using four-state equality (`===`), ignoring
  // crossing timestamp and hold-cycle metadata.
  extern virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);

  // Function: convert2string
  //
  // Formats `data`, `launch_time_ns`, `capture_time_ns`, and `src_hold_cycles`
  // as a concise diagnostic string.
  extern virtual function string convert2string();

endclass : std_cdc_item

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes CDC item payload and timing metadata to idle defaults.
function std_cdc_item::new(string name = "std_cdc_item");
  super.new(name);
  data            = '0;
  launch_time_ns  = 0.0;
  capture_time_ns = 0.0;
  src_hold_cycles = 32'd0;
endfunction : new

// Copies payload and crossing timing fields from rhs into this item.
function void std_cdc_item::do_copy(uvm_object rhs);
  std_cdc_item #(W) rhs_t;
  super.do_copy(rhs);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    uvm_report_error("STD_CDC_ITEM", "do_copy cast failed", UVM_NONE);
    return;
  end
  data            = rhs_t.data;
  launch_time_ns  = rhs_t.launch_time_ns;
  capture_time_ns = rhs_t.capture_time_ns;
  src_hold_cycles = rhs_t.src_hold_cycles;
endfunction : do_copy

// Compares four-state payload equality across clock domains.
function bit std_cdc_item::do_compare(
  uvm_object   rhs,
  uvm_comparer comparer
);
  std_cdc_item #(W) rhs_t;
  bit               ok;
  ok = super.do_compare(rhs, comparer);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    return 1'b0;
  end
  return ok && (data === rhs_t.data);
endfunction : do_compare

// Formats payload and crossing latency metadata for logging.
function string std_cdc_item::convert2string();
  return $sformatf("data='h%0h launch_ns=%0.3f capture_ns=%0.3f hold_cycles=%0d",
    data, launch_time_ns, capture_time_ns, src_hold_cycles);
endfunction : convert2string

`endif // STD_CDC_ITEM_SVH
