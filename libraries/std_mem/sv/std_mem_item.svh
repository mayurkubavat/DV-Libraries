//------------------------------------------------------------------------------
//
// CLASS: std_mem_item
//
// Parameterized <uvm_sequence_item> broadcast on <std_sram_monitor::ap> for
// accepted synchronous SRAM write commands and completed read responses.
//
// CONTRACT
//   * [item.fields] Carries `is_write`, `port_b`, `addr`, `data`, `strb`,
//     `is_poison`, and `cycle` for an `ADDR_W`-addressed, `DATA_W`-bit memory
//     beat with `STRB_W` byte enables.
//   * [item.uvm] Implements `do_copy`, `do_compare`, and `convert2string`
//     directly without `uvm_field_*` macros.
//
//------------------------------------------------------------------------------

`ifndef STD_MEM_ITEM_SVH
`define STD_MEM_ITEM_SVH

//------------------------------------------------------------------------------
// Class: std_mem_item
//
// Parameterized memory transaction item for synchronous SRAM verification.
//------------------------------------------------------------------------------
class std_mem_item #(
  int unsigned ADDR_W = 32'd12,
  int unsigned DATA_W = 32'd64,
  int unsigned STRB_W = (DATA_W / 32'd8)
) extends uvm_sequence_item;

  `uvm_object_param_utils(std_mem_item #(ADDR_W, DATA_W, STRB_W))

  bit                is_write  = 1'b0;
  bit                port_b    = 1'b0;
  logic [ADDR_W-1:0] addr      = '0;
  logic [DATA_W-1:0] data      = '0;
  logic [STRB_W-1:0] strb      = '0;
  bit                is_poison = 1'b0;
  longint unsigned   cycle     = 64'd0;

  // Function: new
  //
  // Creates a memory transaction item named ~name~ with idle defaults.
  extern function new(string name = "std_mem_item");

  // Function: set_beat
  //
  // Populates all transaction fields for one observed SRAM beat.
  extern virtual function void set_beat(
    bit                wr,
    bit                pb,
    logic [ADDR_W-1:0] a,
    logic [DATA_W-1:0] d,
    logic [STRB_W-1:0] s,
    bit                psn,
    longint unsigned   cyc
  );

  // Function: do_copy
  //
  // Copies all transaction fields (`is_write`, `port_b`, `addr`, `data`,
  // `strb`, `is_poison`, and `cycle`) from ~rhs~.
  extern virtual function void do_copy(uvm_object rhs);

  // Function: do_compare
  //
  // Compares transaction payload and control fields against ~rhs~ using
  // four-state equality (`===`) on `addr`, `data`, and `strb`.
  extern virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);

  // Function: convert2string
  //
  // Formats port, direction, address, data, strobe, poison status, and cycle
  // as a concise diagnostic string.
  extern virtual function string convert2string();

endclass : std_mem_item

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes memory transaction fields to deterministic defaults.
function std_mem_item::new(string name = "std_mem_item");
  super.new(name);
  is_write  = 1'b0;
  port_b    = 1'b0;
  addr      = '0;
  data      = '0;
  strb      = '0;
  is_poison = 1'b0;
  cycle     = 64'd0;
endfunction : new

// Assigns all transaction fields for one SRAM beat.
function void std_mem_item::set_beat(
  bit                wr,
  bit                pb,
  logic [ADDR_W-1:0] a,
  logic [DATA_W-1:0] d,
  logic [STRB_W-1:0] s,
  bit                psn,
  longint unsigned   cyc
);
  is_write  = wr;
  port_b    = pb;
  addr      = a;
  data      = d;
  strb      = s;
  is_poison = psn;
  cycle     = cyc;
endfunction : set_beat

// Copies fields from rhs into this item.
function void std_mem_item::do_copy(uvm_object rhs);
  std_mem_item #(ADDR_W, DATA_W, STRB_W) rhs_t;
  super.do_copy(rhs);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    uvm_report_error("STD_MEM_ITEM", "do_copy cast failed", UVM_NONE);
    return;
  end
  is_write  = rhs_t.is_write;
  port_b    = rhs_t.port_b;
  addr      = rhs_t.addr;
  data      = rhs_t.data;
  strb      = rhs_t.strb;
  is_poison = rhs_t.is_poison;
  cycle     = rhs_t.cycle;
endfunction : do_copy

// Compares item fields for exact four-state equality.
function bit std_mem_item::do_compare(uvm_object rhs, uvm_comparer comparer);
  std_mem_item #(ADDR_W, DATA_W, STRB_W) rhs_t;
  bit                                    ok;
  ok = super.do_compare(rhs, comparer);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    return 1'b0;
  end
  return ok &&
         (is_write == rhs_t.is_write) &&
         (port_b == rhs_t.port_b) &&
         (addr === rhs_t.addr) &&
         (data === rhs_t.data) &&
         (strb === rhs_t.strb) &&
         (is_poison == rhs_t.is_poison) &&
         (cycle == rhs_t.cycle);
endfunction : do_compare

// Formats item fields for diagnostic logging.
function string std_mem_item::convert2string();
  return $sformatf("cycle=%0d port=%s op=%s addr='h%0h data='h%0h strb='h%0h poison=%0b",
    cycle, port_b ? "B" : "A", is_write ? "WR" : "RD",
    addr, data, strb, is_poison);
endfunction : convert2string

`endif // STD_MEM_ITEM_SVH
