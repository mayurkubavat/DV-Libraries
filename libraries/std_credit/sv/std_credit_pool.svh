//------------------------------------------------------------------------------
// File: std_credit_pool.svh
// Project: std_credit
// Description: UVM credit pool model with return-latency pipeline and telemetry.
//------------------------------------------------------------------------------
//
// CLASS: std_credit_pool
//
// Models a finite credit-controlled resource pool (PCIe, UCIe, CHI, AXI/NoC
// buffer credits, MSHRs, or reorder tags) with explicit lifecycle state,
// minimum return-latency checking, starvation watchdog accounting, warm-reset
// recovery, and end-of-test leak and vacuity verification.
//
//| std_credit_pool tx_crd = std_credit_pool::type_id::create("tx_crd");
//| tx_crd.configure(32, 32, 4);
//| void'(tx_crd.consume(2, cycle));
//| void'(tx_crd.give_back(2, cycle + 4));
//| void'(tx_crd.check_eot(1'b1));
//
// CONTRACT
//   * [credit.configure] <configure> sets ~max_credits~, ~init_credits~,
//     ~min_ret_latency~, ~allow_end_held~, and ~dynamic_init~, then initializes
//     pool state cleanly.
//   * [credit.reset] <reset> flushes all in-flight return-latency records,
//     clears active starvation streaks, resets ~in_use~ to 0, and transitions to
//     ~STD_CRD_ADVERTISING~ (dynamic/zero init) or ~STD_CRD_ACTIVE~.
//   * [credit.advertise] <advertise> grants post-reset credits up to
//     ~max_credits~ without polluting ~min_avail_seen~ with pre-init zeros.
//   * [credit.consume] <consume> requires ~n <= avail()~; underflow reports a
//     ~STD_CREDIT~ UVM error and leaves pool balances unchanged.
//   * [credit.try_consume] <try_consume> consumes when ~n <= avail()~ and counts
//     a non-error denial otherwise.
//   * [credit.give_back] <give_back> requires ~n <= in_use()~ and checks that
//     every retired credit spent at least ~min_ret_latency~ ticks in flight.
//   * [credit.starve] <step_starvation> counts consecutive stalled cycles when
//     ~tx_want_send~ is asserted and reports a ~STD_CREDIT~ error once the streak
//     exceeds ~max_starve_cyc~.
//   * [credit.eot] <check_eot> reports an EOT leak error when ~in_use() != 0~
//     (unless ~allow_end_held~ is set) and reports vacuity when
//     ~require_exhaustion_witness~ is set while ~min_avail_seen() > 0~.
//------------------------------------------------------------------------------

`ifndef STD_CREDIT_POOL_SVH
`define STD_CREDIT_POOL_SVH

// Class: std_credit_pool
//
// Finite credit pool model with return-latency FIFO and starvation checking.
class std_credit_pool extends uvm_object;
  `uvm_object_utils(std_credit_pool)

  protected std_credit_state_e  m_state = STD_CRD_UNINIT;
  protected int unsigned        m_max_credits = 32'd0;
  protected int unsigned        m_init_credits = 32'd0;
  protected int unsigned        m_granted = 32'd0;
  protected int unsigned        m_min_ret_latency = 32'd0;
  protected bit                 m_allow_end_held = 1'b0;
  protected bit                 m_dynamic_init = 1'b0;
  protected bit                 m_active_sampled = 1'b0;

  protected int unsigned        m_avail = 32'd0;
  protected int unsigned        m_in_use = 32'd0;
  protected int unsigned        m_min_avail_seen = 32'd0;
  protected int unsigned        m_max_in_use_seen = 32'd0;
  protected std_credit_u64_t    m_total_consumed = 64'd0;
  protected std_credit_u64_t    m_total_returned = 64'd0;
  protected std_credit_u64_t    m_exhausted_events = 64'd0;
  protected std_credit_u64_t    m_denied_count = 64'd0;
  protected int unsigned        m_starve_cur_cycles = 32'd0;
  protected int unsigned        m_starve_max_cycles = 32'd0;
  protected int unsigned        m_error_count = 32'd0;
  protected std_credit_flight_t m_flight_q[$] = {};

  // Function: new
  //
  // Creates an unconfigured <std_credit_pool> instance named ~name~ in state
  // ~STD_CRD_UNINIT~. Call <configure> before issuing credit operations.
  function new(string name = "std_credit_pool");
    super.new(name);
    m_state = STD_CRD_UNINIT;
  endfunction : new

  // Function: configure
  //
  // Configures pool capacity ~max_credits~, post-reset initial credit grant
  // ~init_credits~, minimum return pipeline delay ~min_ret_latency~, end-of-test
  // held-credit waiver ~allow_end_held~, and ~dynamic_init~ handshake mode.
  extern virtual function void configure(int unsigned max_credits = 32'd32,
                                         int unsigned init_credits = 32'd32,
                                         int unsigned min_ret_latency = 32'd0,
                                         bit allow_end_held = 1'b0,
                                         bit dynamic_init = 1'b0);

  // Function: reset
  //
  // Performs a warm or cold protocol reset. Clears the in-flight return latency
  // pipeline and active starvation streak, resets ~in_use~ to 0, and seeds
  // available credits to ~m_init_credits~ when ~use_default_init~ is 1 or to
  // ~init_crd~ otherwise.
  extern virtual function void reset(int unsigned init_crd = 32'd0,
                                     bit use_default_init = 1'b1);

  // Function: advertise
  //
  // Grants ~n~ dynamically advertised receiver credits at ~tick~. Used during
  // post-reset link initialization handshakes (~STD_CRD_ADVERTISING~) or dynamic
  // buffer expansion up to ~max_credits~.
  extern virtual function bit advertise(int unsigned n, std_credit_u64_t tick = 64'd0);

  // Function: set_state
  //
  // Explicitly transitions the pool to ~ STD_CRD_ACTIVE ~ (completing post-reset
  // advertisement) or ~ STD_CRD_DRAINING ~ (closing new consumption before EOT).
  extern virtual function void set_state(std_credit_state_e next_state);

  // Function: consume
  //
  // Consumes ~n~ credits at ~tick~. Reports a ~STD_CREDIT~ underflow error and
  // returns 0 if fewer than ~n~ credits are available or if the pool is draining.
  extern virtual function bit consume(int unsigned n = 32'd1,
                                      std_credit_u64_t tick = 64'd0);

  // Function: try_consume
  //
  // Attempts to consume ~n~ credits at ~tick~. Returns 1 and consumes ~n~ when
  // sufficient credits are available; otherwise increments <denied_count> and
  // returns 0 without raising a protocol error.
  extern virtual function bit try_consume(int unsigned n = 32'd1,
                                          std_credit_u64_t tick = 64'd0);

  // Function: give_back
  //
  // Returns ~n~ previously consumed credits at ~tick~. Reports a ~STD_CREDIT~
  // error if ~n~ exceeds ~in_use~ (overflow) or if any returned credit violates
  // ~min_ret_latency~ (premature return).
  extern virtual function bit give_back(int unsigned n = 32'd1,
                                        std_credit_u64_t tick = 64'd0);

  // Function: step_starvation
  //
  // Advances the transmitter starvation watchdog by one cycle. Reports a
  // ~STD_CREDIT~ error when consecutive stalled cycles exceed ~max_starve_cyc~.
  extern virtual function bit step_starvation(bit tx_want_send,
                                              int unsigned max_starve_cyc);

  // Function: check_eot
  //
  // Verifies end-of-test invariants: zero unreturned credits (unless
  // ~allow_end_held~ is set) and, when ~require_exhaustion_witness~ is 1,
  // verifies that ~min_avail_seen() == 0~ was reached.
  extern virtual function bit check_eot(bit require_exhaustion_witness = 1'b0);

  // Function: state
  //
  // Returns the current <std_credit_state_e> lifecycle state of the pool.
  virtual function std_credit_state_e state();
    return m_state;
  endfunction : state

  // Function: max_credits
  //
  // Returns the configured maximum credit capacity of the pool.
  virtual function int unsigned max_credits();
    return m_max_credits;
  endfunction : max_credits

  // Function: avail
  //
  // Returns the number of credits currently available to consume.
  virtual function int unsigned avail();
    return m_avail;
  endfunction : avail

  // Function: in_use
  //
  // Returns the number of credits currently consumed and awaiting return.
  virtual function int unsigned in_use();
    return m_in_use;
  endfunction : in_use

  // Function: min_avail_seen
  //
  // Returns the minimum available credit level observed during active operation.
  virtual function int unsigned min_avail_seen();
    return m_min_avail_seen;
  endfunction : min_avail_seen

  // Function: max_in_use_seen
  //
  // Returns the peak in-flight credit count observed across simulation.
  virtual function int unsigned max_in_use_seen();
    return m_max_in_use_seen;
  endfunction : max_in_use_seen

  // Function: total_consumed
  //
  // Returns the cumulative number of credits consumed across simulation.
  virtual function std_credit_u64_t total_consumed();
    return m_total_consumed;
  endfunction : total_consumed

  // Function: total_returned
  //
  // Returns the cumulative number of credits returned across simulation.
  virtual function std_credit_u64_t total_returned();
    return m_total_returned;
  endfunction : total_returned

  // Function: exhausted_events
  //
  // Returns how many times consumption drove <avail> down to zero.
  virtual function std_credit_u64_t exhausted_events();
    return m_exhausted_events;
  endfunction : exhausted_events

  // Function: denied_count
  //
  // Returns how many <try_consume> calls were denied due to insufficient credits.
  virtual function std_credit_u64_t denied_count();
    return m_denied_count;
  endfunction : denied_count

  // Function: starve_max_cycles
  //
  // Returns the longest streak of consecutive stalled cycles observed.
  virtual function int unsigned starve_max_cycles();
    return m_starve_max_cycles;
  endfunction : starve_max_cycles

  // Function: error_count
  //
  // Returns the total number of protocol or EOT errors reported on this pool.
  virtual function int unsigned error_count();
    return m_error_count;
  endfunction : error_count

  extern protected virtual function bit m_check_ready(string op_name,
                                                      int unsigned n,
                                                      std_credit_u64_t tick);
  extern protected virtual function void m_apply_reset(int unsigned eff_init);
  extern protected virtual function void m_report_err(string msg);

endclass : std_credit_pool

// Out-of-body implementation of std_credit_pool::configure.
function void std_credit_pool::configure(int unsigned max_credits = 32'd32,
                                         int unsigned init_credits = 32'd32,
                                         int unsigned min_ret_latency = 32'd0,
                                         bit allow_end_held = 1'b0,
                                         bit dynamic_init = 1'b0);
  if (max_credits == 32'd0) begin
    m_report_err($sformatf("[%s] configure: max_credits must be > 0", get_name()));
    return;
  end
  if ((!dynamic_init) && (init_credits > max_credits)) begin
    m_report_err($sformatf("[%s] configure: init_credits (%0d) > max_credits (%0d)",
                           get_name(), init_credits, max_credits));
    return;
  end
  m_max_credits = max_credits;
  m_init_credits = dynamic_init ? 32'd0 : init_credits;
  m_min_ret_latency = min_ret_latency;
  m_allow_end_held = allow_end_held;
  m_dynamic_init = dynamic_init;

  m_total_consumed = 64'd0;
  m_total_returned = 64'd0;
  m_exhausted_events = 64'd0;
  m_denied_count = 64'd0;
  m_starve_max_cycles = 32'd0;
  m_error_count = 32'd0;
  m_active_sampled = 1'b0;
  m_min_avail_seen = max_credits;
  m_max_in_use_seen = 32'd0;
  m_apply_reset(m_init_credits);
endfunction : configure

// Out-of-body implementation of std_credit_pool::reset.
function void std_credit_pool::reset(int unsigned init_crd = 32'd0,
                                     bit use_default_init = 1'b1);
  int unsigned eff_init;
  if (m_state == STD_CRD_UNINIT) begin
    m_report_err($sformatf("[%s] reset called before configure()", get_name()));
    return;
  end
  eff_init = use_default_init ? m_init_credits : init_crd;
  if (eff_init > m_max_credits) begin
    m_report_err($sformatf("[%s] reset: init_crd (%0d) > max_credits (%0d)",
                           get_name(), eff_init, m_max_credits));
    return;
  end
  m_apply_reset(eff_init);
endfunction : reset

// Out-of-body implementation of std_credit_pool::advertise.
function bit std_credit_pool::advertise(int unsigned n, std_credit_u64_t tick = 64'd0);
  if (!m_check_ready("advertise", n, tick)) begin
    return 1'b0;
  end
  if ((m_granted + n) > m_max_credits) begin
    m_report_err($sformatf(
      "[%s] Credit advertisement overflow at tick %0d: advertise(%0d) + granted=%0d > max=%0d",
      get_name(), tick, n, m_granted, m_max_credits));
    return 1'b0;
  end
  m_granted += n;
  m_avail += n;
  if (m_active_sampled == 1'b0) begin
    m_min_avail_seen = m_avail;
  end
  if ((m_state == STD_CRD_ADVERTISING) && (m_granted == m_max_credits)) begin
    m_state = STD_CRD_ACTIVE;
    m_active_sampled = 1'b1;
  end
  return 1'b1;
endfunction : advertise

// Out-of-body implementation of std_credit_pool::set_state.
function void std_credit_pool::set_state(std_credit_state_e next_state);
  if (m_state == STD_CRD_UNINIT) begin
    m_report_err($sformatf("[%s] set_state() before configure()", get_name()));
    return;
  end
  if (next_state == STD_CRD_ACTIVE) begin
    m_state = STD_CRD_ACTIVE;
    if (m_active_sampled == 1'b0) begin
      m_min_avail_seen = m_avail;
      m_active_sampled = 1'b1;
    end
  end else if (next_state == STD_CRD_DRAINING) begin
    m_state = STD_CRD_DRAINING;
  end else begin
    m_report_err($sformatf("[%s] set_state: unsupported target state", get_name()));
  end
endfunction : set_state

// Out-of-body implementation of std_credit_pool::consume.
function bit std_credit_pool::consume(int unsigned n = 32'd1,
                                      std_credit_u64_t tick = 64'd0);
  if (!m_check_ready("consume", n, tick)) begin
    return 1'b0;
  end
  if (n > m_avail) begin
    m_report_err($sformatf(
      "[%s] Credit underflow at tick %0d: consume(%0d) with avail=%0d (in_use=%0d, max=%0d)",
      get_name(), tick, n, m_avail, m_in_use, m_max_credits));
    return 1'b0;
  end

  if (m_state == STD_CRD_ADVERTISING) begin
    m_state = STD_CRD_ACTIVE;
    if (m_active_sampled == 1'b0) begin
      m_min_avail_seen = m_avail;
      m_active_sampled = 1'b1;
    end
  end

  m_avail -= n;
  m_in_use += n;
  m_total_consumed += std_credit_u64_t'(n);
  m_starve_cur_cycles = 32'd0;

  if (m_avail < m_min_avail_seen) begin
    m_min_avail_seen = m_avail;
  end
  if (m_in_use > m_max_in_use_seen) begin
    m_max_in_use_seen = m_in_use;
  end
  if (m_avail == 32'd0) begin
    m_exhausted_events++;
  end
  _std_credit_push_flight(m_flight_q, n, tick);
  return 1'b1;
endfunction : consume

// Out-of-body implementation of std_credit_pool::try_consume.
function bit std_credit_pool::try_consume(int unsigned n = 32'd1,
                                          std_credit_u64_t tick = 64'd0);
  if ((m_state == STD_CRD_UNINIT) || (m_state == STD_CRD_DRAINING) || (n == 32'd0)) begin
    return consume(n, tick);
  end
  if (n <= m_avail) begin
    return consume(n, tick);
  end
  m_denied_count++;
  return 1'b0;
endfunction : try_consume

// Out-of-body implementation of std_credit_pool::give_back.
function bit std_credit_pool::give_back(int unsigned n = 32'd1,
                                        std_credit_u64_t tick = 64'd0);
  bit early_err;
  std_credit_u64_t early_tick;

  if (m_state == STD_CRD_UNINIT) begin
    m_report_err($sformatf("[%s] give_back(%0d) at tick %0d before configure()",
                           get_name(), n, tick));
    return 1'b0;
  end
  if (n == 32'd0) begin
    m_report_err($sformatf("[%s] give_back(0) at tick %0d: n must be > 0",
                           get_name(), tick));
    return 1'b0;
  end
  if ((n > m_in_use) || ((m_avail + n) > m_granted)) begin
    m_report_err($sformatf(
      "[%s] Credit overflow at tick %0d: give_back(%0d) with in_use=%0d, avail=%0d, granted=%0d",
      get_name(), tick, n, m_in_use, m_avail, m_granted));
    return 1'b0;
  end

  early_err = 1'b0;
  early_tick = 64'd0;
  _std_credit_pop_flight(m_flight_q, n, tick, m_min_ret_latency, early_err, early_tick);
  m_in_use -= n;
  m_avail += n;
  m_total_returned += std_credit_u64_t'(n);

  if (early_err) begin
    m_report_err($sformatf(
      "[%s] Premature credit return at tick %0d: consumed at tick %0d, min_ret_latency=%0d",
      get_name(), tick, early_tick, m_min_ret_latency));
    return 1'b0;
  end
  return 1'b1;
endfunction : give_back

// Out-of-body implementation of std_credit_pool::step_starvation.
function bit std_credit_pool::step_starvation(bit tx_want_send,
                                              int unsigned max_starve_cyc);
  if ((m_state == STD_CRD_UNINIT) || (m_state == STD_CRD_ADVERTISING) || (!tx_want_send)) begin
    m_starve_cur_cycles = 32'd0;
    return 1'b1;
  end

  m_starve_cur_cycles++;
  if (m_starve_cur_cycles > m_starve_max_cycles) begin
    m_starve_max_cycles = m_starve_cur_cycles;
  end
  if ((max_starve_cyc > 32'd0) && (m_starve_cur_cycles > max_starve_cyc)) begin
    if (m_starve_cur_cycles == (max_starve_cyc + 32'd1)) begin
      m_report_err($sformatf(
        "[%s] Credit starvation: stalled %0d cycles (> max_starve_cyc=%0d, avail=%0d, in_use=%0d)",
        get_name(), m_starve_cur_cycles, max_starve_cyc, m_avail, m_in_use));
    end
    return 1'b0;
  end
  return 1'b1;
endfunction : step_starvation

// Out-of-body implementation of std_credit_pool::check_eot.
function bit std_credit_pool::check_eot(bit require_exhaustion_witness = 1'b0);
  bit ok;
  ok = 1'b1;
  if (m_state == STD_CRD_UNINIT) begin
    m_report_err($sformatf("[%s] check_eot() on unconfigured credit pool", get_name()));
    return 1'b0;
  end

  m_state = STD_CRD_DRAINING;
  if ((m_allow_end_held == 1'b0) && (m_in_use != 32'd0)) begin
    m_report_err($sformatf(
      "[%s] EOT credit leak: in_use=%0d unreturned credits (avail=%0d, granted=%0d, max=%0d)",
      get_name(), m_in_use, m_avail, m_granted, m_max_credits));
    ok = 1'b0;
  end
  if (require_exhaustion_witness && (min_avail_seen() > 32'd0)) begin
    m_report_err($sformatf(
      "[%s] EOT credit vacuity: never exhausted (min_avail_seen=%0d, max=%0d, consumed=%0d)",
      get_name(), min_avail_seen(), m_max_credits, m_total_consumed));
    ok = 1'b0;
  end
  return ok;
endfunction : check_eot

function bit std_credit_pool::m_check_ready(string op_name,
                                            int unsigned n,
                                            std_credit_u64_t tick);
  if (m_state == STD_CRD_UNINIT) begin
    m_report_err($sformatf("[%s] %s(%0d) at tick %0d before configure()",
                           get_name(), op_name, n, tick));
    return 1'b0;
  end
  if (m_state == STD_CRD_DRAINING) begin
    m_report_err($sformatf("[%s] %s(%0d) at tick %0d illegal during STD_CRD_DRAINING",
                           get_name(), op_name, n, tick));
    return 1'b0;
  end
  if (n == 32'd0) begin
    m_report_err($sformatf("[%s] %s(0) at tick %0d: n must be > 0",
                           get_name(), op_name, tick));
    return 1'b0;
  end
  return 1'b1;
endfunction : m_check_ready

function void std_credit_pool::m_apply_reset(int unsigned eff_init);
  m_flight_q.delete();
  m_starve_cur_cycles = 32'd0;
  m_in_use = 32'd0;
  if (eff_init == 32'd0) begin
    m_state = STD_CRD_ADVERTISING;
    m_granted = 32'd0;
    m_avail = 32'd0;
  end else begin
    m_state = STD_CRD_ACTIVE;
    m_granted = eff_init;
    m_avail = eff_init;
    m_active_sampled = 1'b1;
    if (eff_init < m_min_avail_seen) begin
      m_min_avail_seen = eff_init;
    end
  end
endfunction : m_apply_reset

function void std_credit_pool::m_report_err(string msg);
  m_error_count++;
  uvm_report_error("STD_CREDIT", msg, UVM_NONE, `__FILE__, `__LINE__);
endfunction : m_report_err

`endif
