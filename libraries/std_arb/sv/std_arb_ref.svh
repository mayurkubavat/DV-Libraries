//------------------------------------------------------------------------------
//
// CLASS: std_arb_ref
//
// Cycle-accurate reference predictor for `N`-requester synchronous arbiters
// supporting `STD_ARB_ROUND_ROBIN`, `STD_ARB_STRICT_PRI`, and
// `STD_ARB_WEIGHTED_RR`.
//
// Example:
//| std_arb_ref #(4) ref_m = std_arb_ref #(4)::type_id::create("ref_m");
//| int unsigned w[4] = '{4, 2, 1, 1};
//| ref_m.set_policy(STD_ARB_WEIGHTED_RR);
//| ref_m.set_weights(w);
//| ref_m.step(req, ready, exp_gnt);
//
// CONTRACT
//   * [ref.rr] Under `STD_ARB_ROUND_ROBIN`, scans modulo `N` starting at
//     `get_rr_ptr()` and advances the pointer to `(winner + 1) % N` on each
//     accepted grant (`(exp_gnt != '0) && (ready === 1'b1)`).
//   * [ref.sp] Under `STD_ARB_STRICT_PRI`, selects the lowest active index in
//     `0 .. N-1` with zero state update on handshake.
//   * [ref.wrr] Under `STD_ARB_WEIGHTED_RR`, selects the first active requester
//     modulo `N` from `get_rr_ptr()` whose remaining quota is `> 0`; if all
//     active requesters have `0` remaining quota, replenishes per-port quotas
//     from `m_weights` before decrementing the winner's quota and advancing the
//     rotating pointer to `(winner + 1) % N` on accepted grants.
//   * [ref.pure_predict] <predict> computes the combinational grant vector for
//     `req` without mutating internal pointer or quota state.
//
//------------------------------------------------------------------------------

`ifndef STD_ARB_REF_SVH
`define STD_ARB_REF_SVH

//------------------------------------------------------------------------------
// Class: std_arb_ref
//
// Parameterized cycle-accurate arbiter reference predictor.
//------------------------------------------------------------------------------
class std_arb_ref #(int unsigned N = 32'd4) extends uvm_object;

  `uvm_object_param_utils(std_arb_ref #(N))

  typedef logic [N-1:0] vec_t;

  protected std_arb_policy_e m_policy = STD_ARB_ROUND_ROBIN;
  protected int unsigned     m_rr_ptr = 32'd0;
  protected int unsigned     m_weights[0:N-1];
  protected int unsigned     m_quota[0:N-1];

  // Function: new
  //
  // Creates a reference predictor defaulting to `STD_ARB_ROUND_ROBIN` with unit
  // weights across all `N` ports.
  extern function new(string name = "std_arb_ref");

  // Function: set_policy
  //
  // Sets the arbitration policy to ~policy~ and resets pointer and quota state.
  extern virtual function void set_policy(std_arb_policy_e policy);

  // Function: get_policy
  //
  // Returns the currently configured <std_arb_policy_e>.
  extern virtual function std_arb_policy_e get_policy();

  // Function: set_weights
  //
  // Configures per-port WRR weights from ~w~ (each `> 0`) and resets quotas.
  extern virtual function void set_weights(int unsigned w[0:N-1]);

  // Function: get_port_weight
  //
  // Returns the configured weight for port ~idx~.
  extern virtual function int unsigned get_port_weight(int unsigned idx);

  // Function: get_port_quota
  //
  // Returns the remaining WRR quota for port ~idx~ in the current round.
  extern virtual function int unsigned get_port_quota(int unsigned idx);

  // Function: set_rr_ptr
  //
  // Sets the round-robin priority pointer to `ptr % N`.
  extern virtual function void set_rr_ptr(int unsigned ptr);

  // Function: get_rr_ptr
  //
  // Returns the current rotating priority pointer (`0 .. N-1`).
  extern virtual function int unsigned get_rr_ptr();

  // Function: reset
  //
  // Resets the rotating pointer to `0` and reloads all port quotas from weights.
  extern virtual function void reset();

  // Function: predict
  //
  // Returns the combinational one-hot grant vector for ~req~ without advancing
  // pointer or quota state.
  extern virtual function vec_t predict(vec_t req);

  // Function: step
  //
  // Computes ~exp_gnt~ for ~req~ and advances internal state when
  // `(exp_gnt != '0) && (ready === 1'b1)`.
  extern virtual function void step(
    input  vec_t req,
    input  logic ready,
    output vec_t exp_gnt
  );

  extern protected virtual function int m_select_winner(
    vec_t req,
    output bit need_replenish
  );

endclass : std_arb_ref

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes unit weights and resets pointer/quotas.
function std_arb_ref::new(string name = "std_arb_ref");
  super.new(name);
  for (int unsigned i = 32'd0; i < N; i++) begin
    m_weights[i] = 32'd1;
    m_quota[i]   = 32'd1;
  end
  m_rr_ptr = 32'd0;
endfunction : new

// Updates policy and resets state.
function void std_arb_ref::set_policy(std_arb_policy_e policy);
  m_policy = policy;
  reset();
endfunction : set_policy

// Returns active arbitration policy.
function std_arb_policy_e std_arb_ref::get_policy();
  return m_policy;
endfunction : get_policy

// Validates positive weights, stores them, and resets state.
function void std_arb_ref::set_weights(int unsigned w[0:N-1]);
  for (int unsigned i = 32'd0; i < N; i++) begin
    int unsigned wi;
    wi = w[i];
    if (wi == 32'd0) begin
      uvm_report_error("STD_ARB_CFG",
        $sformatf("[%s] set_weights: port %0d weight must be > 0", get_name(), i),
        UVM_NONE);
      return;
    end
  end
  for (int unsigned i = 32'd0; i < N; i++) begin
    m_weights[i] = w[i];
  end
  reset();
endfunction : set_weights

// Returns configured weight for port idx.
function int unsigned std_arb_ref::get_port_weight(int unsigned idx);
  if (idx >= N) begin
    return 32'd0;
  end
  return m_weights[idx];
endfunction : get_port_weight

// Returns remaining WRR quota for port idx.
function int unsigned std_arb_ref::get_port_quota(int unsigned idx);
  if (idx >= N) begin
    return 32'd0;
  end
  return m_quota[idx];
endfunction : get_port_quota

// Sets rotating priority pointer modulo N.
function void std_arb_ref::set_rr_ptr(int unsigned ptr);
  m_rr_ptr = (N > 32'd0) ? (ptr % N) : 32'd0;
endfunction : set_rr_ptr

// Returns current rotating priority pointer.
function int unsigned std_arb_ref::get_rr_ptr();
  return m_rr_ptr;
endfunction : get_rr_ptr

// Restores pointer to 0 and reloads quotas from configured weights.
function void std_arb_ref::reset();
  m_rr_ptr = 32'd0;
  for (int unsigned i = 32'd0; i < N; i++) begin
    m_quota[i] = m_weights[i];
  end
endfunction : reset

// Selects winning requester index (-1 if none) and flags WRR replenishment.
function int std_arb_ref::m_select_winner(
  vec_t      req,
  output bit need_replenish
);
  need_replenish = 1'b0;
  if (req == '0) begin
    return -1;
  end

  if (m_policy == STD_ARB_STRICT_PRI) begin
    for (int unsigned i = 32'd0; i < N; i++) begin
      if (req[i] === 1'b1) begin
        return int'(i);
      end
    end
    return -1;
  end

  if (m_policy == STD_ARB_ROUND_ROBIN) begin
    for (int unsigned k = 32'd0; k < N; k++) begin
      int unsigned idx;
      idx = (m_rr_ptr + k) % N;
      if (req[idx] === 1'b1) begin
        return int'(idx);
      end
    end
    return -1;
  end

  for (int unsigned k = 32'd0; k < N; k++) begin
    int unsigned idx;
    idx = (m_rr_ptr + k) % N;
    if ((req[idx] === 1'b1) && (m_quota[idx] > 32'd0)) begin
      return int'(idx);
    end
  end

  need_replenish = 1'b1;
  for (int unsigned k = 32'd0; k < N; k++) begin
    int unsigned idx;
    idx = (m_rr_ptr + k) % N;
    if ((req[idx] === 1'b1) && (m_weights[idx] > 32'd0)) begin
      return int'(idx);
    end
  end
  return -1;
endfunction : m_select_winner

// Predicts combinational one-hot grant vector for req.
function std_arb_ref::vec_t std_arb_ref::predict(vec_t req);
  int   win;
  bit   repl;
  vec_t gnt;
  gnt = '0;
  win = m_select_winner(req, repl);
  if (win >= 0) begin
    gnt[win] = 1'b1;
  end
  return gnt;
endfunction : predict

// Predicts grant and updates pointer/quota state on accepted handshake.
function void std_arb_ref::step(
  input  vec_t req,
  input  logic ready,
  output vec_t exp_gnt
);
  int win;
  bit repl;
  exp_gnt = '0;
  win     = m_select_winner(req, repl);
  if (win >= 0) begin
    exp_gnt[win] = 1'b1;
  end

  if ((win >= 0) && (ready === 1'b1)) begin
    std_arb_u32_t u_win;
    u_win = std_arb_u32_t'(win);
    if (m_policy == STD_ARB_ROUND_ROBIN) begin
      m_rr_ptr = (u_win + 32'd1) % N;
    end else if (m_policy == STD_ARB_WEIGHTED_RR) begin
      if (repl) begin
        for (int unsigned i = 32'd0; i < N; i++) begin
          m_quota[i] = m_weights[i];
        end
      end
      if (m_quota[u_win] > 32'd0) begin
        m_quota[u_win]--;
      end
      m_rr_ptr = (u_win + 32'd1) % N;
    end
  end
endfunction : step

`endif // STD_ARB_REF_SVH
