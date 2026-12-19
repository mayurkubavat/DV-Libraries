//------------------------------------------------------------------------------
//
// CLASS: std_tag_pool
//
// Parameterized UVM driver and sequencer transaction tag allocator managing up
// to `NUM_TAGS = (1 << WIDTH)` unique tags (`0 .. max_active - 1`). Provides
// non-blocking <try_alloc>, zero-polling event-driven blocking <alloc> that
// wakes immediately on <free> or <reset>, double-free checking, and peak
// concurrency telemetry.
//
// Example:
//| std_tag_pool #(4) pool = std_tag_pool #(4)::type_id::create("pool");
//| std_tag_id_t tag;
//| pool.alloc(tag);
//| pool.free(tag);
//
// CONTRACT
//   * [pool.cap] Enforces `1 <= max_active <= NUM_TAGS` via <configure> and
//     maintains `active_count() + available_count() == max_active()`.
//   * [pool.fifo] Reclaims freed tags to the tail of an internal FIFO free list
//     so consecutive allocations rotate across tag IDs rather than hammering `0`.
//   * [pool.block] <alloc> returns in zero time when `available_count() > 0`,
//     otherwise suspends on `m_wake_ev` without clock-edge polling and wakes in
//     the same simulation time slot on <free> or <reset> (or reports
//     `STD_TAG_ALLOC_TIMEOUT` when `timeout_ns > 0` expires first).
//   * [pool.free] <free> reports `STD_TAG_FREE` `UVM_ERROR` if `tag >=
//     max_active()` or `!is_active(tag)`.
//
//------------------------------------------------------------------------------

`ifndef STD_TAG_POOL_SVH
`define STD_TAG_POOL_SVH

//------------------------------------------------------------------------------
// Class: std_tag_pool
//
// Event-driven transaction tag pool for `WIDTH`-bit hardware tag spaces.
//------------------------------------------------------------------------------
class std_tag_pool #(int unsigned WIDTH = 32'd4) extends uvm_object;

  `uvm_object_param_utils(std_tag_pool #(WIDTH))

  localparam int unsigned NUM_TAGS = (32'd1 << WIDTH);

  protected int unsigned m_max_active  = NUM_TAGS;
  protected int unsigned m_active_cnt  = 32'd0;
  protected int unsigned m_peak_active = 32'd0;
  protected int unsigned m_error_cnt   = 32'd0;
  protected bit          m_timed_out   = 1'b0;
  protected bit          m_in_use[0:NUM_TAGS-1];
  protected std_tag_id_t m_free_q[$];
  protected event        m_wake_ev;

  // Function: new
  //
  // Creates a tag pool initialized with all `NUM_TAGS` tags available.
  extern function new(string name = "std_tag_pool");

  // Function: configure
  //
  // Sets the active tag concurrency cap `max_active` (`1 .. NUM_TAGS`), clears
  // cumulative telemetry, and resets the pool.
  extern virtual function void configure(int unsigned max_active = NUM_TAGS);

  // Function: try_alloc
  //
  // Non-blocking allocation returning `1` with ~tag~ assigned when a tag is
  // available, or `0` with `tag = STD_TAG_INVALID` when full.
  extern virtual function bit try_alloc(output std_tag_id_t tag);

  // Task: alloc
  //
  // Allocates a tag into ~tag~, suspending naturally on `m_wake_ev` if all
  // `max_active` tags are in flight and waking immediately on <free> or
  // <reset>. Optional `timeout_ns > 0` bounds wait duration in nanoseconds.
  extern virtual task alloc(
    output std_tag_id_t tag,
    input  int unsigned timeout_ns = 32'd0
  );

  // Function: free
  //
  // Releases active ~tag~ back to the pool and wakes blocked <alloc> waiters,
  // or reports `STD_TAG_FREE` `UVM_ERROR` on invalid or double-freed tags.
  extern virtual function void free(std_tag_id_t tag);

  // Function: reset
  //
  // Clears all active tag ownership, replenishes `0 .. max_active - 1`, and
  // immediately wakes any suspended <alloc> threads.
  extern virtual function void reset();

  // Function: is_active
  //
  // Returns `1` when ~tag~ is within `0 .. max_active - 1` and currently held.
  extern virtual function bit is_active(std_tag_id_t tag);

  // Function: active_count
  //
  // Returns the number of tags currently allocated and in flight.
  extern virtual function int unsigned active_count();

  // Function: available_count
  //
  // Returns the number of tags currently free for immediate allocation.
  extern virtual function int unsigned available_count();

  // Function: peak_active
  //
  // Returns the maximum simultaneous active tag count observed since configure.
  extern virtual function int unsigned peak_active();

  // Function: max_active
  //
  // Returns the configured maximum concurrent active tag limit.
  extern virtual function int unsigned max_active();

  // Function: timed_out
  //
  // Returns `1` when the most recent bounded <alloc> call expired on timeout.
  extern virtual function bit timed_out();

  // Function: error_count
  //
  // Returns the total number of configuration, timeout, or free errors logged.
  extern virtual function int unsigned error_count();

  extern protected virtual function void m_seed_free_list();
  extern protected virtual task m_wait_wake();
  extern protected virtual task m_wait_tag_bounded(
    input  int unsigned timeout_ns,
    output bit          got_tag,
    output std_tag_id_t alloc_tag
  );

endclass : std_tag_pool

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Populates m_free_q with 0 .. m_max_active - 1 and clears m_in_use.
function void std_tag_pool::m_seed_free_list();
  m_free_q.delete();
  m_active_cnt = 32'd0;
  for (int unsigned i = 32'd0; i < NUM_TAGS; i++) begin
    m_in_use[i] = 1'b0;
  end
  for (int unsigned i = 32'd0; i < m_max_active; i++) begin
    m_free_q.push_back(i);
  end
endfunction : m_seed_free_list

// Initializes pool with full NUM_TAGS capacity.
function std_tag_pool::new(string name = "std_tag_pool");
  super.new(name);
  m_max_active = NUM_TAGS;
  m_seed_free_list();
endfunction : new

// Validates max_active bound, resets telemetry, and seeds free list.
function void std_tag_pool::configure(int unsigned max_active = NUM_TAGS);
  if ((max_active == 32'd0) || (max_active > NUM_TAGS)) begin
    m_error_cnt++;
    uvm_report_error("STD_TAG_CFG",
      $sformatf("[%s] configure: max_active=%0d outside 1..%0d",
        get_name(), max_active, NUM_TAGS),
      UVM_NONE, `__FILE__, `__LINE__);
    return;
  end
  m_max_active  = max_active;
  m_peak_active = 32'd0;
  m_error_cnt   = 32'd0;
  m_timed_out   = 1'b0;
  reset();
endfunction : configure

// Attempts non-blocking pop from FIFO free list.
function bit std_tag_pool::try_alloc(output std_tag_id_t tag);
  std_tag_id_t picked;
  if ((m_active_cnt >= m_max_active) || (m_free_q.size() == 0)) begin
    tag = STD_TAG_INVALID;
    return 1'b0;
  end
  picked           = m_free_q.pop_front();
  m_in_use[picked] = 1'b1;
  m_active_cnt++;
  if (m_active_cnt > m_peak_active) begin
    m_peak_active = m_active_cnt;
  end
  tag = picked;
  return 1'b1;
endfunction : try_alloc

// Suspends caller until free() or reset() triggers m_wake_ev.
task std_tag_pool::m_wait_wake();
  @(m_wake_ev);
endtask : m_wait_wake

// Races event-driven tag allocation against timeout_ns without fork output writes.
task std_tag_pool::m_wait_tag_bounded(
  input  int unsigned timeout_ns,
  output bit          got_tag,
  output std_tag_id_t alloc_tag
);
  bit          ok     = 1'b0;
  std_tag_id_t picked = STD_TAG_INVALID;
  fork
    begin
      fork
        begin
          while (!try_alloc(picked)) begin
            m_wait_wake();
          end
          ok = 1'b1;
        end
        begin
          #(1ns * timeout_ns);
        end
      join_any
      disable fork;
    end
  join
  got_tag   = ok;
  alloc_tag = picked;
endtask : m_wait_tag_bounded

// Allocates a tag, blocking without polling when all tags are active.
task std_tag_pool::alloc(
  output std_tag_id_t tag,
  input  int unsigned timeout_ns = 32'd0
);
  std_tag_id_t local_tag;
  bit          got_tag;

  m_timed_out = 1'b0;
  if (try_alloc(local_tag)) begin
    tag = local_tag;
    return;
  end

  if (timeout_ns == 32'd0) begin
    while (!try_alloc(local_tag)) begin
      m_wait_wake();
    end
    tag = local_tag;
    return;
  end

  m_wait_tag_bounded(timeout_ns, got_tag, local_tag);
  tag = local_tag;
  if (!got_tag) begin
    m_timed_out = 1'b1;
    m_error_cnt++;
    uvm_report_error("STD_TAG_ALLOC_TIMEOUT",
      $sformatf("[%s] alloc timed out after %0d ns (%0d/%0d tags active)",
        get_name(), timeout_ns, m_active_cnt, m_max_active),
      UVM_NONE, `__FILE__, `__LINE__);
  end
endtask : alloc

// Validates and returns tag to free list, waking waiting alloc() threads.
function void std_tag_pool::free(std_tag_id_t tag);
  if (tag >= m_max_active) begin
    m_error_cnt++;
    uvm_report_error("STD_TAG_FREE",
      $sformatf("[%s] Out-of-range free(tag=%0d) with max_active=%0d",
        get_name(), tag, m_max_active),
      UVM_NONE, `__FILE__, `__LINE__);
    return;
  end
  if (!m_in_use[tag]) begin
    m_error_cnt++;
    uvm_report_error("STD_TAG_FREE",
      $sformatf("[%s] Double or unallocated free(tag=%0d)", get_name(), tag),
      UVM_NONE, `__FILE__, `__LINE__);
    return;
  end
  m_in_use[tag] = 1'b0;
  m_active_cnt--;
  m_free_q.push_back(tag);
  // uvmcheck:waive-next-line SV-RCE-001
  -> m_wake_ev;
endfunction : free

// Reclaims all tags and wakes any blocked alloc() waiters immediately.
function void std_tag_pool::reset();
  m_timed_out = 1'b0;
  m_seed_free_list();
  // uvmcheck:waive-next-line SV-RCE-001
  -> m_wake_ev;
endfunction : reset

// Checks whether tag is currently allocated.
function bit std_tag_pool::is_active(std_tag_id_t tag);
  if (tag >= m_max_active) begin
    return 1'b0;
  end
  return m_in_use[tag];
endfunction : is_active

// Returns current in-flight tag count.
function int unsigned std_tag_pool::active_count();
  return m_active_cnt;
endfunction : active_count

// Returns current free tag count.
function int unsigned std_tag_pool::available_count();
  return std_tag_id_t'(m_free_q.size());
endfunction : available_count

// Returns peak concurrent active tag count.
function int unsigned std_tag_pool::peak_active();
  return m_peak_active;
endfunction : peak_active

// Returns configured active tag capacity.
function int unsigned std_tag_pool::max_active();
  return m_max_active;
endfunction : max_active

// Returns timeout status of latest bounded alloc().
function bit std_tag_pool::timed_out();
  return m_timed_out;
endfunction : timed_out

// Returns total error count on this pool.
function int unsigned std_tag_pool::error_count();
  return m_error_cnt;
endfunction : error_count

`endif // STD_TAG_POOL_SVH
