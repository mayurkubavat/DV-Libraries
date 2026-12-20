//------------------------------------------------------------------------------
//
// CLASS: std_mem_model
//
// Sparse 64-bit word-indexed associative memory reference model supporting
// byte-enable masking, configurable unwritten-byte initialization policies
// (`STD_MEM_INIT_UNINIT`, `STD_MEM_INIT_ZERO`, `STD_MEM_INIT_SEED`), per-word
// poison tracking, and hex backdoor preload/dump (`load_memh`, `dump_memh`).
//
// Example:
//| std_mem_model #(64) mem = std_mem_model #(64)::type_id::create("mem");
//| mem.set_init_policy(STD_MEM_INIT_SEED, 64'hCAFE_BABE_0000_0001);
//| mem.write(64'hDEAD_BEEF_1000_0000, 64'h1122_3344_5566_7788, 8'h0F);
//| mem.read(64'hDEAD_BEEF_1000_0000, rdata, valid_mask, poison);
//
// CONTRACT
//   * [model.sparse] Stores allocated words in associative arrays indexed by
//     64-bit `word_addr` so high physical addresses consume zero unallocated
//     host memory.
//   * [model.write] <write> merges byte lanes where `wstrb[b] === 1'b1`
//     (`DATA_W == 8 * STRB_W`), marks those byte lanes valid in `m_valid`, and
//     updates per-word `poison` status.
//   * [model.read] <read> assembles `rdata` byte-by-byte from `m_data` where
//     `m_valid[b] === 1'b1` and synthesizes unwritten lanes as `8'h00`
//     (`STD_MEM_INIT_UNINIT` and `STD_MEM_INIT_ZERO`) or deterministic
//     splitmix64 bytes of `(seed ^ word_addr)` (`STD_MEM_INIT_SEED`), returning
//     `valid_mask = m_valid` under `STD_MEM_INIT_UNINIT` and `'1` otherwise so
//     uninitialized-read detection works identically in 2-state and 4-state
//     simulators.
//   * [model.backdoor] <dump_memh> and <load_memh> serialize and restore
//     allocated words using `<word_addr_hex> <data_hex>` lines.
//
//------------------------------------------------------------------------------

`ifndef STD_MEM_MODEL_SVH
`define STD_MEM_MODEL_SVH

//------------------------------------------------------------------------------
// Class: std_mem_model
//
// Sparse 64-bit word-addressed memory reference model with byte validity.
//------------------------------------------------------------------------------
class std_mem_model #(
  int unsigned DATA_W = 32'd64,
  int unsigned STRB_W = (DATA_W / 32'd8)
) extends uvm_object;

  `uvm_object_param_utils(std_mem_model #(DATA_W, STRB_W))

  typedef logic [DATA_W-1:0] data_t;
  typedef logic [STRB_W-1:0] strb_t;

  protected data_t           m_data[longint unsigned];
  protected strb_t           m_valid[longint unsigned];
  protected bit              m_poison[longint unsigned];
  protected std_mem_init_e   m_init_policy = STD_MEM_INIT_UNINIT;
  protected longint unsigned m_init_seed   = 64'h9E37_79B9_7F4A_7C15;

  // Function: new
  //
  // Creates an empty sparse memory model defaulting to `STD_MEM_INIT_UNINIT`.
  extern function new(string name = "std_mem_model");

  // Function: set_init_policy
  //
  // Configures unwritten-byte initialization ~policy~ and deterministic ~seed~.
  extern virtual function void set_init_policy(
    std_mem_init_e   policy,
    longint unsigned seed = 64'h9E37_79B9_7F4A_7C15
  );

  // Function: get_init_policy
  //
  // Returns the active <std_mem_init_e> unwritten-byte initialization policy.
  extern virtual function std_mem_init_e get_init_policy();

  // Function: get_init_seed
  //
  // Returns the 64-bit seed used by `STD_MEM_INIT_SEED`.
  extern virtual function longint unsigned get_init_seed();

  // Function: write
  //
  // Merges enabled ~wstrb~ byte lanes of ~wdata~ into ~word_addr~, marks those
  // lanes valid, and updates ~word_addr~'s ~poison~ flag.
  extern virtual function void write(
    longint unsigned word_addr,
    data_t           wdata,
    strb_t           wstrb  = '1,
    bit              poison = 1'b0
  );

  // Function: read
  //
  // Reads ~word_addr~, synthesizing unwritten byte lanes per `get_init_policy`
  // and returning ~rdata~, ~valid_mask~, and ~poison~.
  extern virtual function void read(
    input  longint unsigned word_addr,
    output data_t           rdata,
    output strb_t           valid_mask,
    output bit              poison
  );

  // Function: set_poison
  //
  // Sets or clears the poison attribute on ~word_addr~ without altering data.
  extern virtual function void set_poison(
    longint unsigned word_addr,
    bit              poison = 1'b1
  );

  // Function: is_poisoned
  //
  // Returns `1'b1` when ~word_addr~ is marked poisoned, else `1'b0`.
  extern virtual function bit is_poisoned(longint unsigned word_addr);

  // Function: clear
  //
  // Deletes all allocated data words, validity masks, and poison flags.
  extern virtual function void clear();

  // Function: reset
  //
  // Alias for <clear> resetting sparse storage while preserving init policy.
  extern virtual function void reset();

  // Function: num_allocated_words
  //
  // Returns the number of sparse word entries currently allocated in `m_data`.
  extern virtual function int unsigned num_allocated_words();

  // Function: dump_memh
  //
  // Writes all allocated words to ~filepath~ in `<word_addr_hex> <data_hex>`
  // line format.
  extern virtual function void dump_memh(string filepath);

  // Function: load_memh
  //
  // Loads `<word_addr_hex> <data_hex>` lines from ~filepath~ as full-strobe
  // writes into sparse storage.
  extern virtual function void load_memh(string filepath);

  extern protected virtual function longint unsigned m_hash64(longint unsigned x);
  extern protected virtual function logic [7:0] m_init_byte(
    longint unsigned word_addr,
    int unsigned     byte_idx
  );

endclass : std_mem_model

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes sparse memory model instance.
function std_mem_model::new(string name = "std_mem_model");
  super.new(name);
endfunction : new

// Updates initialization policy and hash seed.
function void std_mem_model::set_init_policy(
  std_mem_init_e   policy,
  longint unsigned seed = 64'h9E37_79B9_7F4A_7C15
);
  m_init_policy = policy;
  m_init_seed   = seed;
endfunction : set_init_policy

// Returns current initialization policy.
function std_mem_init_e std_mem_model::get_init_policy();
  return m_init_policy;
endfunction : get_init_policy

// Returns current initialization seed.
function longint unsigned std_mem_model::get_init_seed();
  return m_init_seed;
endfunction : get_init_seed

// Computes deterministic 64-bit splitmix64 avalanching hash.
function longint unsigned std_mem_model::m_hash64(longint unsigned x);
  longint unsigned z;
  z = x + 64'h9E37_79B9_7F4A_7C15;
  z = (z ^ (z >> 32'd30)) * 64'hBF58_476D_1CE4_E5B9;
  z = (z ^ (z >> 32'd27)) * 64'h94D0_49BB_1331_11EB;
  return z ^ (z >> 32'd31);
endfunction : m_hash64

// Synthesizes one unwritten byte according to m_init_policy.
function logic [7:0] std_mem_model::m_init_byte(
  longint unsigned word_addr,
  int unsigned     byte_idx
);
  longint unsigned chunk_in;
  logic [63:0]     hv;
  int unsigned     lane;
  if (m_init_policy != STD_MEM_INIT_SEED) begin
    return 8'h00;
  end
  chunk_in = (m_init_seed ^ word_addr) +
             (64'h9E37_79B9_7F4A_7C15 * (byte_idx >> 32'd3));
  hv       = m_hash64(chunk_in);
  lane     = byte_idx & 32'd7;
  return hv[(lane * 32'd8) +: 32'd8];
endfunction : m_init_byte

// Merges byte-masked write data and updates validity and poison maps.
function void std_mem_model::write(
  longint unsigned word_addr,
  data_t           wdata,
  strb_t           wstrb  = '1,
  bit              poison = 1'b0
);
  data_t cur_data;
  strb_t cur_valid;
  if ((wstrb == '0) && !poison && !m_poison.exists(word_addr)) begin
    return;
  end
  cur_data  = m_data.exists(word_addr)  ? m_data[word_addr]  : '0;
  cur_valid = m_valid.exists(word_addr) ? m_valid[word_addr] : '0;
  for (int unsigned b = 32'd0; b < STRB_W; b++) begin
    if (wstrb[b] === 1'b1) begin
      cur_data[(b * 32'd8) +: 32'd8] = wdata[(b * 32'd8) +: 32'd8];
      cur_valid[b]                   = 1'b1;
    end
  end
  if (wstrb != '0) begin
    m_data[word_addr]  = cur_data;
    m_valid[word_addr] = cur_valid;
  end
  set_poison(word_addr, poison);
endfunction : write

// Constructs read word byte-by-byte and outputs validity mask and poison flag.
function void std_mem_model::read(
  input  longint unsigned word_addr,
  output data_t           rdata,
  output strb_t           valid_mask,
  output bit              poison
);
  data_t raw_data;
  strb_t raw_valid;
  raw_data  = m_data.exists(word_addr)  ? m_data[word_addr]  : '0;
  raw_valid = m_valid.exists(word_addr) ? m_valid[word_addr] : '0;
  rdata     = '0;
  for (int unsigned b = 32'd0; b < STRB_W; b++) begin
    if (raw_valid[b] === 1'b1) begin
      rdata[(b * 32'd8) +: 32'd8] = raw_data[(b * 32'd8) +: 32'd8];
    end else begin
      rdata[(b * 32'd8) +: 32'd8] = m_init_byte(word_addr, b);
    end
  end
  valid_mask = (m_init_policy == STD_MEM_INIT_UNINIT) ? raw_valid : '1;
  poison     = m_poison.exists(word_addr) ? m_poison[word_addr] : 1'b0;
endfunction : read

// Marks or unmarks word_addr as poisoned.
function void std_mem_model::set_poison(
  longint unsigned word_addr,
  bit              poison = 1'b1
);
  if (poison) begin
    m_poison[word_addr] = 1'b1;
  end else if (m_poison.exists(word_addr)) begin
    m_poison.delete(word_addr);
  end
endfunction : set_poison

// Queries whether word_addr is marked poisoned.
function bit std_mem_model::is_poisoned(longint unsigned word_addr);
  return m_poison.exists(word_addr) ? m_poison[word_addr] : 1'b0;
endfunction : is_poisoned

// Clears all sparse associative storage maps.
function void std_mem_model::clear();
  m_data.delete();
  m_valid.delete();
  m_poison.delete();
endfunction : clear

// Resets sparse storage by clearing allocated entries.
function void std_mem_model::reset();
  clear();
endfunction : reset

// Returns count of allocated words in m_data.
function int unsigned std_mem_model::num_allocated_words();
  return std_mem_u32_t'(m_data.num());
endfunction : num_allocated_words

// Dumps allocated words to hex file in ascending word_addr order.
function void std_mem_model::dump_memh(string filepath);
  int              fd;
  longint unsigned addr;
  data_t           rval;
  strb_t           vmask;
  bit              psn;
  fd = $fopen(filepath, "w");
  if (fd == 0) begin
    uvm_report_error("STD_MEM_IO",
      $sformatf("[%s] dump_memh failed to open '%s'", get_name(), filepath),
      UVM_NONE, `__FILE__, `__LINE__);
    return;
  end
  if (m_data.first(addr)) begin
    do begin
      read(addr, rval, vmask, psn);
      $fdisplay(fd, "%016h %0h", addr, rval);
    end while (m_data.next(addr));
  end
  $fclose(fd);
endfunction : dump_memh

// Loads word_addr and data hex pairs from filepath into sparse storage.
function void std_mem_model::load_memh(string filepath);
  int              fd;
  int              rc;
  longint unsigned addr;
  data_t           val;
  fd = $fopen(filepath, "r");
  if (fd == 0) begin
    uvm_report_error("STD_MEM_IO",
      $sformatf("[%s] load_memh failed to open '%s'", get_name(), filepath),
      UVM_NONE, `__FILE__, `__LINE__);
    return;
  end
  while (!$feof(fd)) begin
    rc = $fscanf(fd, "%h %h", addr, val);
    if (rc == 32'sd2) begin
      write(addr, val, '1, 1'b0);
    end else begin
      break;
    end
  end
  $fclose(fd);
endfunction : load_memh

`endif // STD_MEM_MODEL_SVH
