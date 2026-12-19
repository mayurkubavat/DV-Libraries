//------------------------------------------------------------------------------
//
// CLASS: std_ecc_item
//
// Parameterized <uvm_sequence_item> broadcast on <std_ecc_monitor::ap> for each
// decoded ECC word (`raw_data`, `raw_ecc`, `corr_data`, `syndrome`, `status`,
// and completion `cycle`).
//
// CONTRACT
//   * [item.fields] Carries `DATA_W`-bit `raw_data` and `corr_data`,
//     `ECC_W`-bit `raw_ecc` and `syndrome`, <std_ecc_status_e> `status`, and
//     sample `cycle`.
//   * [item.uvm] Implements `do_copy`, `do_compare`, and `convert2string`
//     directly with zero `uvm_field_*` macros.
//
//------------------------------------------------------------------------------

`ifndef STD_ECC_ITEM_SVH
`define STD_ECC_ITEM_SVH

//------------------------------------------------------------------------------
// Class: std_ecc_item
//
// Parameterized ECC decode transaction item for `(DATA_W, ECC_W)` codewords.
//------------------------------------------------------------------------------
class std_ecc_item #(
  int unsigned DATA_W = 32'd64,
  int unsigned ECC_W  = 32'd8
) extends uvm_sequence_item;

  `uvm_object_param_utils(std_ecc_item #(DATA_W, ECC_W))

  const static string type_name = "std_ecc_item";

  logic [DATA_W-1:0] raw_data  = '0;
  logic [ECC_W-1:0]  raw_ecc   = '0;
  logic [DATA_W-1:0] corr_data = '0;
  logic [ECC_W-1:0]  syndrome  = '0;
  std_ecc_status_e   status    = STD_ECC_NONE;
  longint unsigned   cycle     = 64'd0;

  // Function: new
  //
  // Creates an ECC sequence item named ~name~ with clean idle defaults.
  extern function new(string name = "std_ecc_item");

  // Function: get_type_name
  //
  // Returns the canonical class type name `"std_ecc_item"`.
  virtual function string get_type_name();
    return type_name;
  endfunction : get_type_name

  // Function: populate
  //
  // Assigns all transaction fields (`raw_data`, `raw_ecc`, `corr_data`,
  // `syndrome`, `status`, and `cycle`) in a single call.
  extern virtual function void populate(
    logic [DATA_W-1:0] raw_d,
    logic [ECC_W-1:0]  raw_e,
    logic [DATA_W-1:0] corr_d,
    logic [ECC_W-1:0]  syn,
    std_ecc_status_e   st,
    longint unsigned   cyc
  );

  // Function: do_copy
  //
  // Copies `raw_data`, `raw_ecc`, `corr_data`, `syndrome`, `status`, and
  // `cycle` from ~rhs~.
  extern virtual function void do_copy(uvm_object rhs);

  // Function: do_compare
  //
  // Compares `raw_data`, `raw_ecc`, `corr_data`, `syndrome`, and `status`
  // against ~rhs~ using four-state equality (`===`).
  extern virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);

  // Function: convert2string
  //
  // Formats item fields as a concise diagnostic string.
  extern virtual function string convert2string();

endclass : std_ecc_item

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes item fields to clean idle defaults.
function std_ecc_item::new(string name = "std_ecc_item");
  super.new(name);
  raw_data  = '0;
  raw_ecc   = '0;
  corr_data = '0;
  syndrome  = '0;
  status    = STD_ECC_NONE;
  cycle     = 64'd0;
endfunction : new

// Populates all transaction fields at once.
function void std_ecc_item::populate(
  logic [DATA_W-1:0] raw_d,
  logic [ECC_W-1:0]  raw_e,
  logic [DATA_W-1:0] corr_d,
  logic [ECC_W-1:0]  syn,
  std_ecc_status_e   st,
  longint unsigned   cyc
);
  raw_data  = raw_d;
  raw_ecc   = raw_e;
  corr_data = corr_d;
  syndrome  = syn;
  status    = st;
  cycle     = cyc;
endfunction : populate

// Deep-copies all ECC transaction fields from rhs.
function void std_ecc_item::do_copy(uvm_object rhs);
  std_ecc_item #(DATA_W, ECC_W) rhs_t;
  super.do_copy(rhs);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    uvm_report_error("STD_ECC_ITEM", "do_copy cast failed", UVM_NONE);
    return;
  end
  raw_data  = rhs_t.raw_data;
  raw_ecc   = rhs_t.raw_ecc;
  corr_data = rhs_t.corr_data;
  syndrome  = rhs_t.syndrome;
  status    = rhs_t.status;
  cycle     = rhs_t.cycle;
endfunction : do_copy

// Compares payload, syndrome, and status fields for four-state equality.
function bit std_ecc_item::do_compare(uvm_object rhs, uvm_comparer comparer);
  std_ecc_item #(DATA_W, ECC_W) rhs_t;
  bit                           ok;
  ok = super.do_compare(rhs, comparer);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    return 1'b0;
  end
  return ok &&
         (raw_data === rhs_t.raw_data) &&
         (raw_ecc === rhs_t.raw_ecc) &&
         (corr_data === rhs_t.corr_data) &&
         (syndrome === rhs_t.syndrome) &&
         (status == rhs_t.status);
endfunction : do_compare

// Formats ECC item fields for diagnostic logging.
function string std_ecc_item::convert2string();
  return $sformatf(
    "cycle=%0d status=%s raw_data='h%0h raw_ecc='h%0h corr_data='h%0h syndrome='h%0h",
    cycle, status.name(), raw_data, raw_ecc, corr_data, syndrome);
endfunction : convert2string

`endif // STD_ECC_ITEM_SVH
