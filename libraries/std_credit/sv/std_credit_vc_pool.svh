//------------------------------------------------------------------------------
// File: std_credit_vc_pool.svh
// Project: std_credit
// Description: Multi-VC dedicated floor + shared overflow credit pool model.
//------------------------------------------------------------------------------
//
// CLASS: std_credit_vc_pool
//
// Models multi-virtual-channel links (PCIe, UCIe, CHI, NoC) where each virtual
// channel ~vc~ owns a private dedicated credit floor (~vc_dedicated[vc]~) and
// may borrow overflow credits from a common shared pool (~shared_max~).
//
// Consumption draws from a VC's dedicated floor first and borrows any remainder
// from the shared pool. Credit return on a VC restores its borrowed shared
// credits first before replenishing its dedicated floor, and strictly isolates
// per-VC ownership so one VC can never return credits held by another VC.
//
//| int unsigned ded_cfg[] = '{4, 4};
//| std_credit_vc_pool vc_crd = std_credit_vc_pool::type_id::create("vc_crd");
//| vc_crd.configure_vc(2, ded_cfg, 8, 2);
//| void'(vc_crd.consume_vc(0, 6, 10));
//| void'(vc_crd.give_back_vc(0, 6, 14));
//| void'(vc_crd.check_eot(1'b0));
//
// CONTRACT
//   * [credit.vc_cfg] <configure_vc> configures ~num_vc~ channels with dedicated
//     floors ~vc_dedicated[vc]~ and a common ~shared_max~ pool.
//   * [credit.vc_consume] <consume_vc> takes dedicated credits of ~vc~ first and
//     borrows the balance from ~shared_avail~; underflow is a ~STD_CREDIT~ error.
//   * [credit.vc_return] <give_back_vc> restores ~vc~'s borrowed shared credits
//     first and then its dedicated floor; returning more than ~vc~ holds (even
//     when other VCs hold credits) or returning before ~min_ret_latency~ is a
//     ~STD_CREDIT~ error.
//   * [credit.vc_eot] <check_eot> verifies zero held dedicated or shared credits
//     across every VC (unless ~allow_end_held~ is set) and checks exhaustion
//     witness when ~require_exhaustion_witness~ is set.
//------------------------------------------------------------------------------

`ifndef STD_CREDIT_VC_POOL_SVH
`define STD_CREDIT_VC_POOL_SVH

// Class: std_credit_vc_pool
//
// Multi-VC credit pool with per-VC dedicated floor and shared overflow pool.
class std_credit_vc_pool extends uvm_object;
  `uvm_object_utils(std_credit_vc_pool)

  protected std_credit_state_e     m_vc_state = STD_CRD_UNINIT;
  protected int unsigned           m_num_vc = 32'd0;
  protected int unsigned           m_shared_max = 32'd0;
  protected int unsigned           m_shared_avail = 32'd0;
  protected int unsigned           m_shared_in_use = 32'd0;
  protected int unsigned           m_min_shared_avail_seen = 32'd0;
  protected int unsigned           m_min_ret_latency = 32'd0;
  protected bit                    m_allow_end_held = 1'b0;
  protected int unsigned           m_vc_reset_count = 32'd0;
  protected int unsigned           m_vc_error_count = 32'd0;
  protected std_credit_vc_entry_t  m_vc[] = {};
  protected std_credit_vc_flight_t m_flight_q[$] = {};

  // Function: new
  //
  // Creates an unconfigured <std_credit_vc_pool> named ~name~ in ~STD_CRD_UNINIT~.
  function new(string name = "std_credit_vc_pool");
    super.new(name);
    m_vc_state = STD_CRD_UNINIT;
  endfunction : new

  // Function: configure_vc
  //
  // Configures ~num_vc~ virtual channels with per-VC dedicated floor capacities
  // ~vc_dedicated~, common overflow pool capacity ~shared_max~, optional return
  // pipeline minimum delay ~min_ret_latency~, and EOT waiver ~allow_end_held~.
  extern virtual function void configure_vc(input int unsigned num_vc,
                                            const ref int unsigned vc_dedicated[],
                                            input int unsigned shared_max,
                                            input int unsigned min_ret_latency = 32'd0,
                                            input bit allow_end_held = 1'b0);

  // Function: reset
  //
  // Restores all per-VC dedicated floors and the shared pool to full capacity,
  // clears borrowed counts and the in-flight return latency queue, and enters
  // ~STD_CRD_ACTIVE~.
  extern virtual function void reset();

  // Function: avail_vc
  //
  // Returns the total credits currently consumable by ~vc~ (its free dedicated
  // floor credits plus currently free shared overflow credits).
  extern virtual function int unsigned avail_vc(int unsigned vc);

  // Function: consume_vc
  //
  // Consumes ~n~ credits on ~vc~ at ~tick~, drawing from ~vc~'s dedicated floor
  // first and borrowing the remainder from the shared pool.
  extern virtual function bit consume_vc(int unsigned vc,
                                         int unsigned n = 32'd1,
                                         std_credit_u64_t tick = 64'd0);

  // Function: try_consume_vc
  //
  // Attempts to consume ~n~ credits on ~vc~ at ~tick~ without raising an
  // underflow error when insufficient credits are free.
  extern virtual function bit try_consume_vc(int unsigned vc,
                                             int unsigned n = 32'd1,
                                             std_credit_u64_t tick = 64'd0);

  // Function: give_back_vc
  //
  // Returns ~n~ credits on ~vc~ at ~tick~, restoring borrowed shared credits
  // first and rejecting returns exceeding ~vc~'s own held balance.
  extern virtual function bit give_back_vc(int unsigned vc,
                                           int unsigned n = 32'd1,
                                           std_credit_u64_t tick = 64'd0);

  // Function: check_eot
  //
  // Verifies end-of-test invariants across all virtual channels and the shared
  // pool: checks for zero unreturned credits and optional exhaustion witness.
  extern virtual function bit check_eot(bit require_exhaustion_witness = 1'b0);

  // Function: vc_pool_state
  //
  // Returns the current <std_credit_state_e> lifecycle state of the VC pool.
  virtual function std_credit_state_e vc_pool_state();
    return m_vc_state;
  endfunction : vc_pool_state

  // Function: num_vc
  //
  // Returns the number of configured virtual channels.
  virtual function int unsigned num_vc();
    return m_num_vc;
  endfunction : num_vc

  // Function: shared_max
  //
  // Returns the configured maximum capacity of the shared overflow pool.
  virtual function int unsigned shared_max();
    return m_shared_max;
  endfunction : shared_max

  // Function: shared_avail
  //
  // Returns the number of free credits currently in the shared overflow pool.
  virtual function int unsigned shared_avail();
    return m_shared_avail;
  endfunction : shared_avail

  // Function: shared_in_use
  //
  // Returns the total shared overflow credits currently borrowed across all VCs.
  virtual function int unsigned shared_in_use();
    return m_shared_in_use;
  endfunction : shared_in_use

  // Function: vc_dedicated_avail
  //
  // Returns the free dedicated floor credits currently available on ~vc~.
  extern virtual function int unsigned vc_dedicated_avail(int unsigned vc);

  // Function: vc_shared_borrowed
  //
  // Returns the shared overflow credits currently borrowed by ~vc~.
  extern virtual function int unsigned vc_shared_borrowed(int unsigned vc);

  // Function: vc_in_use
  //
  // Returns total credits (dedicated + borrowed shared) currently held by ~vc~.
  extern virtual function int unsigned vc_in_use(int unsigned vc);

  // Function: min_shared_avail_seen
  //
  // Returns the minimum <shared_avail> observed across simulation.
  virtual function int unsigned min_shared_avail_seen();
    return m_min_shared_avail_seen;
  endfunction : min_shared_avail_seen

  // Function: min_avail_seen
  //
  // Returns the lowest per-VC available credit watermark across all VCs.
  extern virtual function int unsigned min_avail_seen();

  // Function: total_consumed
  //
  // Returns cumulative credits consumed across all VCs.
  extern virtual function std_credit_u64_t total_consumed();

  // Function: total_returned
  //
  // Returns cumulative credits returned across all VCs.
  extern virtual function std_credit_u64_t total_returned();

  // Function: error_count
  //
  // Returns the total number of protocol or EOT errors reported on this VC pool.
  virtual function int unsigned error_count();
    return (m_vc_state == STD_CRD_UNINIT) ? m_vc_error_count : m_vc_error_count;
  endfunction : error_count

  extern protected virtual function bit m_check_vc_idx(int unsigned vc, string caller);
  extern protected virtual function void m_apply_reset(bit count_reset);
  extern protected virtual function void m_report_vc_err(string msg);

endclass : std_credit_vc_pool

// Out-of-body implementation of std_credit_vc_pool::configure_vc.
function void std_credit_vc_pool::configure_vc(input int unsigned num_vc,
                                               const ref int unsigned vc_dedicated[],
                                               input int unsigned shared_max,
                                               input int unsigned min_ret_latency = 32'd0,
                                               input bit allow_end_held = 1'b0);
  int unsigned total_cap;
  std_credit_u32_t cfg_sz;
  cfg_sz = std_credit_u32_t'(vc_dedicated.size());
  if (num_vc == 32'd0) begin
    m_report_vc_err($sformatf("[%s] configure_vc: num_vc must be > 0", get_name()));
    return;
  end
  if (cfg_sz != num_vc) begin
    m_report_vc_err($sformatf("[%s] configure_vc: vc_dedicated.size() (%0d) != num_vc (%0d)",
                              get_name(), cfg_sz, num_vc));
    return;
  end
  total_cap = shared_max;
  for (int unsigned v = 32'd0; v < num_vc; v++) begin
    total_cap += vc_dedicated[v];
  end
  if (total_cap == 32'd0) begin
    m_report_vc_err($sformatf("[%s] configure_vc: total capacity must be > 0", get_name()));
    return;
  end

  m_num_vc = num_vc;
  m_shared_max = shared_max;
  m_min_ret_latency = min_ret_latency;
  m_allow_end_held = allow_end_held;
  m_vc = new[num_vc];
  for (int unsigned v = 32'd0; v < num_vc; v++) begin
    m_vc[v].ded_max = vc_dedicated[v];
    m_vc[v].ded_avail = vc_dedicated[v];
    m_vc[v].ded_in_use = 32'd0;
    m_vc[v].shr_borrowed = 32'd0;
    m_vc[v].min_avail_seen = vc_dedicated[v] + shared_max;
    m_vc[v].max_in_use_seen = 32'd0;
    m_vc[v].total_consumed = 64'd0;
    m_vc[v].total_returned = 64'd0;
    m_vc[v].exhausted_events = 64'd0;
    m_vc[v].denied_count = 64'd0;
  end
  m_vc_reset_count = 32'd0;
  m_vc_error_count = 32'd0;
  m_min_shared_avail_seen = shared_max;
  m_apply_reset(1'b0);
endfunction : configure_vc

// Out-of-body implementation of std_credit_vc_pool::reset.
function void std_credit_vc_pool::reset();
  if (m_vc_state == STD_CRD_UNINIT) begin
    m_report_vc_err($sformatf("[%s] reset() called before configure_vc()", get_name()));
    return;
  end
  m_apply_reset(1'b1);
endfunction : reset

// Out-of-body implementation of std_credit_vc_pool::avail_vc.
function int unsigned std_credit_vc_pool::avail_vc(int unsigned vc);
  if (!m_check_vc_idx(vc, "avail_vc")) begin
    return 32'd0;
  end
  return m_vc[vc].ded_avail + m_shared_avail;
endfunction : avail_vc

// Out-of-body implementation of std_credit_vc_pool::consume_vc.
function bit std_credit_vc_pool::consume_vc(int unsigned vc,
                                            int unsigned n = 32'd1,
                                            std_credit_u64_t tick = 64'd0);
  int unsigned vc_avail;
  int unsigned take_ded;
  int unsigned take_shr;
  int unsigned cur_held;

  if (!m_check_vc_idx(vc, "consume_vc")) begin
    return 1'b0;
  end
  if (m_vc_state == STD_CRD_DRAINING) begin
    m_report_vc_err($sformatf("[%s] VC%0d consume_vc(%0d) at tick %0d during STD_CRD_DRAINING",
                              get_name(), vc, n, tick));
    return 1'b0;
  end
  if (n == 32'd0) begin
    m_report_vc_err($sformatf("[%s] VC%0d consume_vc(0) at tick %0d: n must be > 0",
                              get_name(), vc, tick));
    return 1'b0;
  end

  vc_avail = m_vc[vc].ded_avail + m_shared_avail;
  if (n > vc_avail) begin
    m_report_vc_err($sformatf(
      "[%s] VC%0d credit underflow at tick %0d: consume_vc(%0d) > avail=%0d (ded=%0d, shr=%0d)",
      get_name(), vc, tick, n, vc_avail, m_vc[vc].ded_avail, m_shared_avail));
    return 1'b0;
  end

  take_ded = (n <= m_vc[vc].ded_avail) ? n : m_vc[vc].ded_avail;
  take_shr = n - take_ded;

  m_vc[vc].ded_avail -= take_ded;
  m_vc[vc].ded_in_use += take_ded;
  m_vc[vc].shr_borrowed += take_shr;
  m_shared_avail -= take_shr;
  m_shared_in_use += take_shr;
  m_vc[vc].total_consumed += std_credit_u64_t'(n);

  cur_held = m_vc[vc].ded_in_use + m_vc[vc].shr_borrowed;
  if (cur_held > m_vc[vc].max_in_use_seen) begin
    m_vc[vc].max_in_use_seen = cur_held;
  end
  if (m_shared_avail < m_min_shared_avail_seen) begin
    m_min_shared_avail_seen = m_shared_avail;
  end
  for (int unsigned k = 32'd0; k < m_num_vc; k++) begin
    int unsigned k_avail;
    k_avail = m_vc[k].ded_avail + m_shared_avail;
    if (k_avail < m_vc[k].min_avail_seen) begin
      m_vc[k].min_avail_seen = k_avail;
    end
  end
  if ((m_vc[vc].ded_avail + m_shared_avail) == 32'd0) begin
    m_vc[vc].exhausted_events++;
  end

  _std_credit_push_vc_flight(m_flight_q, vc, n, tick);
  return 1'b1;
endfunction : consume_vc

// Out-of-body implementation of std_credit_vc_pool::try_consume_vc.
function bit std_credit_vc_pool::try_consume_vc(int unsigned vc,
                                                int unsigned n = 32'd1,
                                                std_credit_u64_t tick = 64'd0);
  if (!m_check_vc_idx(vc, "try_consume_vc")) begin
    return 1'b0;
  end
  if ((m_vc_state == STD_CRD_DRAINING) || (n == 32'd0)) begin
    return consume_vc(vc, n, tick);
  end
  if (n <= (m_vc[vc].ded_avail + m_shared_avail)) begin
    return consume_vc(vc, n, tick);
  end
  m_vc[vc].denied_count++;
  return 1'b0;
endfunction : try_consume_vc

// Out-of-body implementation of std_credit_vc_pool::give_back_vc.
function bit std_credit_vc_pool::give_back_vc(int unsigned vc,
                                              int unsigned n = 32'd1,
                                              std_credit_u64_t tick = 64'd0);
  int unsigned vc_held;
  int unsigned ret_shr;
  int unsigned ret_ded;
  bit early_err;
  std_credit_u64_t early_tick;

  if (!m_check_vc_idx(vc, "give_back_vc")) begin
    return 1'b0;
  end
  if (n == 32'd0) begin
    m_report_vc_err($sformatf("[%s] VC%0d give_back_vc(0) at tick %0d: n must be > 0",
                              get_name(), vc, tick));
    return 1'b0;
  end

  vc_held = m_vc[vc].ded_in_use + m_vc[vc].shr_borrowed;
  if (n > vc_held) begin
    m_report_vc_err($sformatf(
      "[%s] VC%0d illegal return at tick %0d: give_back_vc(%0d) > held=%0d (ded=%0d, shr=%0d, pool_shr=%0d)",
      get_name(), vc, tick, n, vc_held,
      m_vc[vc].ded_in_use, m_vc[vc].shr_borrowed, m_shared_in_use));
    return 1'b0;
  end

  early_err = 1'b0;
  early_tick = 64'd0;
  _std_credit_pop_vc_flight(m_flight_q, vc, n, tick, m_min_ret_latency, early_err, early_tick);

  ret_shr = (n <= m_vc[vc].shr_borrowed) ? n : m_vc[vc].shr_borrowed;
  ret_ded = n - ret_shr;

  m_vc[vc].shr_borrowed -= ret_shr;
  m_shared_in_use -= ret_shr;
  m_shared_avail += ret_shr;
  m_vc[vc].ded_in_use -= ret_ded;
  m_vc[vc].ded_avail += ret_ded;
  m_vc[vc].total_returned += std_credit_u64_t'(n);

  if (early_err) begin
    m_report_vc_err($sformatf(
      "[%s] VC%0d premature credit return at tick %0d: consumed at tick %0d, min_ret_latency=%0d",
      get_name(), vc, tick, early_tick, m_min_ret_latency));
    return 1'b0;
  end
  return 1'b1;
endfunction : give_back_vc

// Out-of-body implementation of std_credit_vc_pool::check_eot.
function bit std_credit_vc_pool::check_eot(bit require_exhaustion_witness = 1'b0);
  bit ok;
  ok = 1'b1;
  if (m_vc_state == STD_CRD_UNINIT) begin
    m_report_vc_err($sformatf("[%s] check_eot() on unconfigured VC credit pool", get_name()));
    return 1'b0;
  end

  m_vc_state = STD_CRD_DRAINING;
  if (m_allow_end_held == 1'b0) begin
    for (int unsigned v = 32'd0; v < m_num_vc; v++) begin
      int unsigned v_held;
      v_held = m_vc[v].ded_in_use + m_vc[v].shr_borrowed;
      if (v_held != 32'd0) begin
        m_report_vc_err($sformatf(
          "[%s] EOT VC%0d credit leak: held=%0d (ded_in_use=%0d, shr_borrowed=%0d)",
          get_name(), v, v_held, m_vc[v].ded_in_use, m_vc[v].shr_borrowed));
        ok = 1'b0;
      end
    end
  end
  if (require_exhaustion_witness && (min_avail_seen() > 32'd0)) begin
    m_report_vc_err($sformatf(
      "[%s] EOT VC credit vacuity: no VC exhausted (min_avail=%0d, min_shared_avail=%0d)",
      get_name(), min_avail_seen(), m_min_shared_avail_seen));
    ok = 1'b0;
  end
  return ok;
endfunction : check_eot

// Out-of-body implementation of std_credit_vc_pool::vc_dedicated_avail.
function int unsigned std_credit_vc_pool::vc_dedicated_avail(int unsigned vc);
  if (!m_check_vc_idx(vc, "vc_dedicated_avail")) begin
    return 32'd0;
  end
  return m_vc[vc].ded_avail;
endfunction : vc_dedicated_avail

// Out-of-body implementation of std_credit_vc_pool::vc_shared_borrowed.
function int unsigned std_credit_vc_pool::vc_shared_borrowed(int unsigned vc);
  if (!m_check_vc_idx(vc, "vc_shared_borrowed")) begin
    return 32'd0;
  end
  return m_vc[vc].shr_borrowed;
endfunction : vc_shared_borrowed

// Out-of-body implementation of std_credit_vc_pool::vc_in_use.
function int unsigned std_credit_vc_pool::vc_in_use(int unsigned vc);
  if (!m_check_vc_idx(vc, "vc_in_use")) begin
    return 32'd0;
  end
  return m_vc[vc].ded_in_use + m_vc[vc].shr_borrowed;
endfunction : vc_in_use

// Out-of-body implementation of std_credit_vc_pool::min_avail_seen.
function int unsigned std_credit_vc_pool::min_avail_seen();
  int unsigned min_v;
  if ((m_vc_state == STD_CRD_UNINIT) || (m_num_vc == 32'd0)) begin
    return 32'd0;
  end
  min_v = m_vc[0].min_avail_seen;
  for (int unsigned v = 32'd1; v < m_num_vc; v++) begin
    if (m_vc[v].min_avail_seen < min_v) begin
      min_v = m_vc[v].min_avail_seen;
    end
  end
  return min_v;
endfunction : min_avail_seen

// Out-of-body implementation of std_credit_vc_pool::total_consumed.
function std_credit_u64_t std_credit_vc_pool::total_consumed();
  std_credit_u64_t sum_c;
  sum_c = 64'd0;
  for (int unsigned v = 32'd0; v < m_num_vc; v++) begin
    sum_c += m_vc[v].total_consumed;
  end
  return sum_c;
endfunction : total_consumed

// Out-of-body implementation of std_credit_vc_pool::total_returned.
function std_credit_u64_t std_credit_vc_pool::total_returned();
  std_credit_u64_t sum_r;
  sum_r = 64'd0;
  for (int unsigned v = 32'd0; v < m_num_vc; v++) begin
    sum_r += m_vc[v].total_returned;
  end
  return sum_r;
endfunction : total_returned

function bit std_credit_vc_pool::m_check_vc_idx(int unsigned vc, string caller);
  if (m_vc_state == STD_CRD_UNINIT) begin
    m_report_vc_err($sformatf("[%s] %s called before configure_vc()", get_name(), caller));
    return 1'b0;
  end
  if (vc >= m_num_vc) begin
    m_report_vc_err($sformatf("[%s] %s: vc index %0d out of range [0:%0d]",
                              get_name(), caller, vc, m_num_vc - 32'd1));
    return 1'b0;
  end
  return 1'b1;
endfunction : m_check_vc_idx

function void std_credit_vc_pool::m_apply_reset(bit count_reset);
  std_credit_u32_t vc_cnt;
  vc_cnt = std_credit_u32_t'(m_vc.size());
  m_flight_q.delete();
  m_shared_avail = m_shared_max;
  m_shared_in_use = 32'd0;
  if (count_reset) begin
    m_vc_reset_count++;
  end
  for (int unsigned v = 32'd0; v < vc_cnt; v++) begin
    int unsigned init_av;
    m_vc[v].ded_avail = m_vc[v].ded_max;
    m_vc[v].ded_in_use = 32'd0;
    m_vc[v].shr_borrowed = 32'd0;
    init_av = m_vc[v].ded_max + m_shared_max;
    if (init_av < m_vc[v].min_avail_seen) begin
      m_vc[v].min_avail_seen = init_av;
    end
  end
  m_vc_state = STD_CRD_ACTIVE;
endfunction : m_apply_reset

function void std_credit_vc_pool::m_report_vc_err(string msg);
  m_vc_error_count = m_vc_error_count + 32'd1;
  uvm_report_error("STD_CREDIT", msg, UVM_NONE, `__FILE__, `__LINE__);
endfunction : m_report_vc_err

`endif
