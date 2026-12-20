//------------------------------------------------------------------------------
//
// CLASS: std_arb_item
//
// Parameterized <uvm_sequence_item> broadcast on <std_arb_monitor::ap> for each
// accepted grant handshake (`(gnt != '0) && ready`).
//
// CONTRACT
//   * [item.fields] Records sampled `req`, `gnt`, `winner_idx` (`0 .. N-1`, or
//     `-1` when none), and `cycle` for one accepted arbitration grant.
//   * [item.uvm] Implements `do_copy`, `do_compare`, and `convert2string`
//     directly with zero `uvm_field_*` macros.
//
//------------------------------------------------------------------------------

`ifndef STD_ARB_ITEM_SVH
`define STD_ARB_ITEM_SVH

//------------------------------------------------------------------------------
// Class: std_arb_item
//
// Parameterized arbitration transaction item for `N`-port arbiters.
//------------------------------------------------------------------------------
class std_arb_item #(int unsigned N = 32'd4) extends uvm_sequence_item;

  `uvm_object_param_utils(std_arb_item #(N))

  logic [N-1:0]    req        = '0;
  logic [N-1:0]    gnt        = '0;
  int              winner_idx = -1;
  longint unsigned cycle      = 64'd0;

  // Function: new
  //
  // Creates an arbitration item named ~name~ with idle defaults.
  extern function new(string name = "std_arb_item");

  // Function: do_copy
  //
  // Copies `req`, `gnt`, `winner_idx`, and `cycle` from ~rhs~.
  extern virtual function void do_copy(uvm_object rhs);

  // Function: do_compare
  //
  // Compares `req`, `gnt`, `winner_idx`, and `cycle` against ~rhs~.
  extern virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);

  // Function: convert2string
  //
  // Formats `cycle`, `winner_idx`, `req`, and `gnt` as a concise string.
  extern virtual function string convert2string();

endclass : std_arb_item

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes arbitration item fields to idle defaults.
function std_arb_item::new(string name = "std_arb_item");
  super.new(name);
  req        = '0;
  gnt        = '0;
  winner_idx = -1;
  cycle      = 64'd0;
endfunction : new

// Copies fields from rhs into this item.
function void std_arb_item::do_copy(uvm_object rhs);
  std_arb_item #(N) rhs_t;
  super.do_copy(rhs);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    uvm_report_error("STD_ARB_ITEM", "do_copy cast failed", UVM_NONE);
    return;
  end
  req        = rhs_t.req;
  gnt        = rhs_t.gnt;
  winner_idx = rhs_t.winner_idx;
  cycle      = rhs_t.cycle;
endfunction : do_copy

// Compares item fields for exact four-state equality.
function bit std_arb_item::do_compare(uvm_object rhs, uvm_comparer comparer);
  std_arb_item #(N) rhs_t;
  bit               ok;
  ok = super.do_compare(rhs, comparer);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    return 1'b0;
  end
  return ok &&
         (req === rhs_t.req) &&
         (gnt === rhs_t.gnt) &&
         (winner_idx == rhs_t.winner_idx) &&
         (cycle == rhs_t.cycle);
endfunction : do_compare

// Formats item fields for diagnostic logging.
function string std_arb_item::convert2string();
  return $sformatf("cycle=%0d winner=%0d req='b%0b gnt='b%0b",
    cycle, winner_idx, req, gnt);
endfunction : convert2string

`endif // STD_ARB_ITEM_SVH
