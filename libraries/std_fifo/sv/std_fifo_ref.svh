//------------------------------------------------------------------------------
//
// CLASS: std_fifo_ref
//
// Cycle-accurate golden FIFO reference model for synchronous `DEPTH`-entry
// FIFOs storing payload type `T`. Tracks queued items with `push_cycle`
// timestamps, modulo-`DEPTH` write/read pointer wrap events, configurable
// `almost_full` / `almost_empty` watermarks, simultaneous `push && pop` when
// full (`allow_full_push_pop`), and cut-through empty bypass
// (`allow_empty_bypass`).
//
// Example:
//| std_fifo_ref #(logic [31:0], 8) ref_m;
//| ref_m = std_fifo_ref #(logic [31:0], 8)::type_id::create("ref_m");
//| ref_m.set_watermarks(6, 2);
//| ref_m.set_allow_empty_bypass(1'b1);
//
// CONTRACT
//   * [ref.queue] Stores up to `DEPTH` entries in FIFO order along with their
//     acceptance `push_cycle`, resetting queue contents and pointers on
//     <reset> while preserving watermark and bypass configuration.
//   * [ref.flags] Reports `is_full() == (occupancy == DEPTH)`,
//     `is_empty() == (occupancy == 0)`, `is_almost_full() == (occupancy >=
//     afull_thresh)`, and `is_almost_empty() == (occupancy <= aempty_thresh)`.
//   * [ref.corners] Accepts simultaneous `push && pop` when full iff
//     `allow_full_push_pop` (default `1'b1`), and accepts cut-through
//     `push && pop` when empty iff `allow_empty_bypass` (default `1'b0`).
//   * [ref.wrap] Advances modulo-`DEPTH` write and read pointers on non-bypass
//     storage pushes and pops, incrementing the wrap count whenever either
//     pointer wraps from `DEPTH - 1` back to `0`.
//
//------------------------------------------------------------------------------

`ifndef STD_FIFO_REF_SVH
`define STD_FIFO_REF_SVH

//------------------------------------------------------------------------------
// Class: std_fifo_ref
//
// Parameterized golden synchronous FIFO queue and status predictor.
//------------------------------------------------------------------------------
class std_fifo_ref #(
  type         T     = logic [31:0],
  int unsigned DEPTH = 32'd16
) extends uvm_object;

  `uvm_object_param_utils(std_fifo_ref #(T, DEPTH))

  typedef T value_t;

  const static string type_name = "std_fifo_ref";

  typedef struct {
    T                data;
    longint unsigned push_cycle;
  } entry_t;

  typedef struct {
    bit              overflow;
    bit              underflow;
    bit              push_accepted;
    bit              pop_accepted;
    bit              was_bypass;
    bit              sim_full_push_pop;
    int unsigned     wrap_delta;
    value_t          exp_pop_data;
    longint unsigned exp_push_cycle;
    int unsigned     exp_residency;
  } step_res_t;

  protected entry_t          m_q[$];
  protected int unsigned     m_wr_ptr              = 32'd0;
  protected int unsigned     m_rd_ptr              = 32'd0;
  protected longint unsigned m_wrap_count          = 64'd0;
  protected int unsigned     m_afull_thresh        = (DEPTH > 32'd1) ? (DEPTH - 32'd1) : 32'd1;
  protected int unsigned     m_aempty_thresh       = 32'd1;
  protected bit              m_allow_full_push_pop = 1'b1;
  protected bit              m_allow_empty_bypass  = 1'b0;

  // Function: new
  //
  // Creates an empty golden FIFO reference model with default watermarks
  // (`afull_thresh = DEPTH - 1`, `aempty_thresh = 1`).
  extern function new(string name = "std_fifo_ref");

  // Function: get_type_name
  //
  // Returns the canonical class type name `"std_fifo_ref"`.
  virtual function string get_type_name();
    return type_name;
  endfunction : get_type_name

  // Function: reset
  //
  // Clears queued entries, write/read pointers, and wrap count while keeping
  // configured watermarks and corner-case enables intact.
  extern virtual function void reset();

  // Function: set_watermarks
  //
  // Configures `almost_full` threshold ~afull_th~ (`occupancy >= afull_th`)
  // and `almost_empty` threshold ~aempty_th~ (`occupancy <= aempty_th`).
  extern virtual function void set_watermarks(
    int unsigned afull_th,
    int unsigned aempty_th
  );

  // Function: get_afull_thresh
  //
  // Returns the configured `almost_full` occupancy threshold.
  extern virtual function int unsigned get_afull_thresh();

  // Function: get_aempty_thresh
  //
  // Returns the configured `almost_empty` occupancy threshold.
  extern virtual function int unsigned get_aempty_thresh();

  // Function: set_allow_full_push_pop
  //
  // Enables or disables legal simultaneous `push && pop` while full.
  extern virtual function void set_allow_full_push_pop(bit en);

  // Function: get_allow_full_push_pop
  //
  // Returns `1'b1` when simultaneous `push && pop` while full is legal.
  extern virtual function bit get_allow_full_push_pop();

  // Function: set_allow_empty_bypass
  //
  // Enables or disables cut-through `push && pop` bypass while empty.
  extern virtual function void set_allow_empty_bypass(bit en);

  // Function: get_allow_empty_bypass
  //
  // Returns `1'b1` when cut-through `push && pop` while empty is legal.
  extern virtual function bit get_allow_empty_bypass();

  // Function: get_occupancy
  //
  // Returns the number of items currently stored in the golden FIFO (`0..DEPTH`).
  extern virtual function int unsigned get_occupancy();

  // Function: is_full
  //
  // Returns `1'b1` when `get_occupancy() == DEPTH`.
  extern virtual function bit is_full();

  // Function: is_empty
  //
  // Returns `1'b1` when `get_occupancy() == 0`.
  extern virtual function bit is_empty();

  // Function: is_almost_full
  //
  // Returns `1'b1` when `get_occupancy() >= get_afull_thresh()`.
  extern virtual function bit is_almost_full();

  // Function: is_almost_empty
  //
  // Returns `1'b1` when `get_occupancy() <= get_aempty_thresh()`.
  extern virtual function bit is_almost_empty();

  // Function: get_wr_ptr
  //
  // Returns the simulated modulo-`DEPTH` write pointer (`0 .. DEPTH-1`).
  extern virtual function int unsigned get_wr_ptr();

  // Function: get_rd_ptr
  //
  // Returns the simulated modulo-`DEPTH` read pointer (`0 .. DEPTH-1`).
  extern virtual function int unsigned get_rd_ptr();

  // Function: get_wrap_count
  //
  // Returns the number of write/read pointer wrap-around events since reset.
  extern virtual function longint unsigned get_wrap_count();

  // Function: front_data
  //
  // Returns the head item's `data` without mutating state (or default `T` if empty).
  extern virtual function value_t front_data();

  // Function: step
  //
  // Advances the golden FIFO by one active clock edge for ~push~, ~push_data~,
  // and ~pop~ at ~cycle~, populating ~res~ with legality and popped item state.
  extern virtual function void step(
    input  bit              push,
    input  value_t          push_data,
    input  bit              pop,
    input  longint unsigned cycle,
    output step_res_t       res
  );

  extern protected virtual function int unsigned m_adv_ptr(inout int unsigned ptr);
  extern protected virtual function void m_classify_xfer(
    input  bit        push,
    input  bit        pop,
    input  bit        pre_full,
    input  bit        pre_empty,
    output step_res_t res
  );

endclass : std_fifo_ref

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes empty queue and default watermark thresholds.
function std_fifo_ref::new(string name = "std_fifo_ref");
  super.new(name);
  reset();
endfunction : new

// Clears golden queue, write/read pointers, and wrap count.
function void std_fifo_ref::reset();
  m_q.delete();
  m_wr_ptr     = 32'd0;
  m_rd_ptr     = 32'd0;
  m_wrap_count = 64'd0;
endfunction : reset

// Sets almost-full and almost-empty watermark thresholds.
function void std_fifo_ref::set_watermarks(
  int unsigned afull_th,
  int unsigned aempty_th
);
  m_afull_thresh  = afull_th;
  m_aempty_thresh = aempty_th;
endfunction : set_watermarks

// Returns almost-full occupancy threshold.
function int unsigned std_fifo_ref::get_afull_thresh();
  return m_afull_thresh;
endfunction : get_afull_thresh

// Returns almost-empty occupancy threshold.
function int unsigned std_fifo_ref::get_aempty_thresh();
  return m_aempty_thresh;
endfunction : get_aempty_thresh

// Configures simultaneous push+pop legality when full.
function void std_fifo_ref::set_allow_full_push_pop(bit en);
  m_allow_full_push_pop = en;
endfunction : set_allow_full_push_pop

// Returns simultaneous push+pop legality flag when full.
function bit std_fifo_ref::get_allow_full_push_pop();
  return m_allow_full_push_pop;
endfunction : get_allow_full_push_pop

// Configures cut-through push+pop bypass legality when empty.
function void std_fifo_ref::set_allow_empty_bypass(bit en);
  m_allow_empty_bypass = en;
endfunction : set_allow_empty_bypass

// Returns cut-through push+pop bypass legality flag when empty.
function bit std_fifo_ref::get_allow_empty_bypass();
  return m_allow_empty_bypass;
endfunction : get_allow_empty_bypass

// Returns current golden queue occupancy.
function int unsigned std_fifo_ref::get_occupancy();
  return std_fifo_u32_t'(m_q.size());
endfunction : get_occupancy

// Returns 1 when golden queue holds DEPTH entries.
function bit std_fifo_ref::is_full();
  return (get_occupancy() == DEPTH);
endfunction : is_full

// Returns 1 when golden queue is empty.
function bit std_fifo_ref::is_empty();
  return (m_q.size() == 0);
endfunction : is_empty

// Returns 1 when occupancy meets or exceeds afull_thresh.
function bit std_fifo_ref::is_almost_full();
  return (get_occupancy() >= m_afull_thresh);
endfunction : is_almost_full

// Returns 1 when occupancy is at or below aempty_thresh.
function bit std_fifo_ref::is_almost_empty();
  return (get_occupancy() <= m_aempty_thresh);
endfunction : is_almost_empty

// Returns current simulated write pointer.
function int unsigned std_fifo_ref::get_wr_ptr();
  return m_wr_ptr;
endfunction : get_wr_ptr

// Returns current simulated read pointer.
function int unsigned std_fifo_ref::get_rd_ptr();
  return m_rd_ptr;
endfunction : get_rd_ptr

// Returns cumulative pointer wrap events since last reset.
function longint unsigned std_fifo_ref::get_wrap_count();
  return m_wrap_count;
endfunction : get_wrap_count

// Peeks head item data without popping.
function std_fifo_ref::value_t std_fifo_ref::front_data();
  value_t empty_v;
  if (m_q.size() == 0) begin
    return empty_v;
  end
  return m_q[0].data;
endfunction : front_data

// Advances modulo-DEPTH pointer and returns 1 on wrap-around.
function int unsigned std_fifo_ref::m_adv_ptr(inout int unsigned ptr);
  if ((ptr + 32'd1) >= DEPTH) begin
    ptr = 32'd0;
    m_wrap_count++;
    return 32'd1;
  end
  ptr++;
  return 32'd0;
endfunction : m_adv_ptr

// Computes protocol legality flags and zeroes step result defaults.
function void std_fifo_ref::m_classify_xfer(
  input  bit        push,
  input  bit        pop,
  input  bit        pre_full,
  input  bit        pre_empty,
  output step_res_t res
);
  value_t zero_v;
  bit     full_ok;
  bit     empty_ok;

  full_ok               = m_allow_full_push_pop && pop;
  empty_ok              = m_allow_empty_bypass && push;
  res.overflow          = push && pre_full && !full_ok;
  res.underflow         = pop && pre_empty && !empty_ok;
  res.push_accepted     = push && !res.overflow;
  res.pop_accepted      = pop && !res.underflow;
  res.was_bypass        = 1'b0;
  res.sim_full_push_pop = 1'b0;
  res.wrap_delta        = 32'd0;
  res.exp_pop_data      = zero_v;
  res.exp_push_cycle    = 64'd0;
  res.exp_residency     = 32'd0;
endfunction : m_classify_xfer

// Evaluates one synchronous push/pop cycle and updates golden queue and pointers.
function void std_fifo_ref::step(
  input  bit              push,
  input  value_t          push_data,
  input  bit              pop,
  input  longint unsigned cycle,
  output step_res_t       res
);
  bit pre_full;
  bit pre_empty;

  pre_full  = is_full();
  pre_empty = is_empty();
  m_classify_xfer(push, pop, pre_full, pre_empty, res);

  if (res.push_accepted && res.pop_accepted && pre_empty) begin
    res.was_bypass     = 1'b1;
    res.exp_pop_data   = push_data;
    res.exp_push_cycle = cycle;
    return;
  end

  if (pre_full && res.push_accepted) begin
    res.sim_full_push_pop = res.pop_accepted;
  end

  if (res.pop_accepted) begin
    entry_t front_e;
    front_e            = m_q.pop_front();
    res.exp_pop_data   = front_e.data;
    res.exp_push_cycle = front_e.push_cycle;
    res.exp_residency  = std_fifo_u32_t'(cycle - front_e.push_cycle);
    res.wrap_delta    += m_adv_ptr(m_rd_ptr);
  end

  if (res.push_accepted) begin
    entry_t new_e;
    new_e.data       = push_data;
    new_e.push_cycle = cycle;
    m_q.push_back(new_e);
    res.wrap_delta  += m_adv_ptr(m_wr_ptr);
  end
endfunction : step

`endif // STD_FIFO_REF_SVH
