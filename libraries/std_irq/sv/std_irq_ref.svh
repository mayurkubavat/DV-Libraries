//------------------------------------------------------------------------------
//
// CLASS: std_irq_ref
//
// Cycle-accurate reference predictor for `N`-vector synchronous interrupt
// controllers supporting per-vector sticky W1C/W1S vs raw-level capture
// (<std_irq_src_mode_e>), configurable W1C race resolution
// (<std_irq_race_prio_e>), configurable mask polarity, and combinational level,
// registered level, or 1-cycle MSI pulse `irq_out` generation
// (<std_irq_out_mode_e>).
//
// Example:
//| std_irq_ref #(16) ref_m = std_irq_ref #(16)::type_id::create("ref_m");
//| ref_m.set_all_src_modes(STD_IRQ_STICKY_W1C);
//| ref_m.set_src_mode(12, STD_IRQ_LEVEL_RAW);
//| ref_m.set_race_prio(STD_IRQ_HW_SET_WINS);
//| ref_m.set_out_mode(STD_IRQ_OUT_LEVEL_COMB);
//| ref_m.step(hw_set, w1c_en ? w1c_data : '0, w1s_en ? w1s_data : '0, mask,
//|            exp_status, exp_pending, exp_irq_out);
//
// CONTRACT
//   * [ref.ff_timing] Models synchronous `always_ff @(posedge clk)` timing: on
//     cycle `t`, `STD_IRQ_STICKY_W1C` vectors output the flip-flop state latched
//     from cycle `t-1`, while inputs `hw_set`, `sw_w1c_en`/`sw_w1c_data`, and
//     `sw_w1s_en`/`sw_w1s_data` sampled on cycle `t` update the sticky flip-flop
//     for cycle `t+1`. `STD_IRQ_LEVEL_RAW` vectors bypass the sticky flip-flop
//     and reflect `hw_set[i]` directly on cycle `t`.
//   * [ref.race] For `STD_IRQ_STICKY_W1C` vectors with `set_i = hw_set[i] ||
//     (sw_w1s_en && sw_w1s_data[i])` and `clr_i = sw_w1c_en && sw_w1c_data[i]`,
//     `STD_IRQ_HW_SET_WINS` updates `sticky_q[i] = (sticky_q[i] & ~clr_i) | set_i`
//     (preventing lost hardware interrupts on concurrent W1C), whereas
//     `STD_IRQ_SW_CLR_WINS` updates `sticky_q[i] = (sticky_q[i] | set_i) & ~clr_i`.
//   * [ref.mask] Computes `exp_pending = exp_status & (mask_active_high ?
//     ~irq_mask : irq_mask)` on cycle `t`.
//   * [ref.out] Computes `exp_irq_out` on cycle `t` as `|exp_pending` under
//     `STD_IRQ_OUT_LEVEL_COMB`, cycle `t-1`'s `|exp_pending` under
//     `STD_IRQ_OUT_LEVEL_REG`, or `|(exp_pending & ~prev_pending_q)` under
//     `STD_IRQ_OUT_PULSE_NEW`.
//   * [ref.reset] <reset> clears `sticky_q`, `prev_pending_q`, and `irq_out_q`
//     to `'0` while preserving configured source, race, mask, and output modes.
//
//------------------------------------------------------------------------------

`ifndef STD_IRQ_REF_SVH
`define STD_IRQ_REF_SVH

//------------------------------------------------------------------------------
// Class: std_irq_ref
//
// Parameterized cycle-accurate interrupt controller reference predictor.
//------------------------------------------------------------------------------
class std_irq_ref #(int unsigned N = 32'd16) extends uvm_object;

  `uvm_object_param_utils(std_irq_ref #(N))

  typedef logic [N-1:0] vec_t;

  protected std_irq_src_mode_e  m_src_mode[0:N-1];
  protected std_irq_race_prio_e m_race_prio        = STD_IRQ_HW_SET_WINS;
  protected bit                 m_mask_active_high = 1'b1;
  protected std_irq_out_mode_e  m_out_mode         = STD_IRQ_OUT_LEVEL_COMB;

  protected vec_t m_sticky_q       = '0;
  protected vec_t m_prev_pending_q = '0;
  protected logic m_irq_out_q      = 1'b0;
  protected vec_t m_last_status    = '0;
  protected vec_t m_last_pending   = '0;
  protected logic m_last_irq_out   = 1'b0;

  // Function: new
  //
  // Creates a reference predictor defaulting to `STD_IRQ_STICKY_W1C` across all
  // `N` vectors, `STD_IRQ_HW_SET_WINS`, active-high mask, and combinational
  // level `irq_out`.
  extern function new(string name = "std_irq_ref");

  // Function: set_src_mode
  //
  // Configures capture mode ~mode~ (`STD_IRQ_STICKY_W1C` or `STD_IRQ_LEVEL_RAW`)
  // for vector ~idx~.
  extern virtual function void set_src_mode(
    int unsigned       idx,
    std_irq_src_mode_e mode
  );

  // Function: set_all_src_modes
  //
  // Configures capture mode ~mode~ uniformly across all `0 .. N-1` vectors.
  extern virtual function void set_all_src_modes(std_irq_src_mode_e mode);

  // Function: get_src_mode
  //
  // Returns the configured <std_irq_src_mode_e> for vector ~idx~.
  extern virtual function std_irq_src_mode_e get_src_mode(int unsigned idx);

  // Function: set_race_prio
  //
  // Sets the same-cycle set-vs-W1C resolution rule to ~prio~.
  extern virtual function void set_race_prio(std_irq_race_prio_e prio);

  // Function: get_race_prio
  //
  // Returns the active <std_irq_race_prio_e> resolution rule.
  extern virtual function std_irq_race_prio_e get_race_prio();

  // Function: set_mask_active_high
  //
  // Configures mask polarity (`1'b1` = `irq_mask[i]==1` disables pending;
  // `1'b0` = `irq_mask[i]==1` enables pending).
  extern virtual function void set_mask_active_high(bit active_high);

  // Function: get_mask_active_high
  //
  // Returns `1'b1` when `irq_mask` is active-high disable, else `1'b0`.
  extern virtual function bit get_mask_active_high();

  // Function: set_out_mode
  //
  // Configures aggregated `irq_out` behavior to ~mode~.
  extern virtual function void set_out_mode(std_irq_out_mode_e mode);

  // Function: get_out_mode
  //
  // Returns the configured <std_irq_out_mode_e>.
  extern virtual function std_irq_out_mode_e get_out_mode();

  // Function: get_sticky_state
  //
  // Returns the currently latched `N`-bit sticky flip-flop vector.
  extern virtual function vec_t get_sticky_state();

  // Function: reset
  //
  // Clears internal sticky, previous-pending, and registered-output state to `'0`.
  extern virtual function void reset();

  // Function: predict
  //
  // Computes current-cycle ~exp_status~, ~exp_pending~, and ~exp_irq_out~ for
  // ~hw_set~ and ~irq_mask~ without advancing registered flip-flop state.
  extern virtual function void predict(
    input  vec_t hw_set,
    input  vec_t irq_mask,
    output vec_t exp_status,
    output vec_t exp_pending,
    output logic exp_irq_out
  );

  // Function: step
  //
  // Predicts current-cycle ~exp_status~, ~exp_pending~, and ~exp_irq_out~, then
  // advances registered sticky, previous-pending, and output flip-flops for
  // cycle `t+1` using active clear mask ~sw_w1c_vec~ and set mask ~sw_w1s_vec~.
  extern virtual function void step(
    input  vec_t hw_set,
    input  vec_t sw_w1c_vec,
    input  vec_t sw_w1s_vec,
    input  vec_t irq_mask,
    output vec_t exp_status,
    output vec_t exp_pending,
    output logic exp_irq_out
  );

endclass : std_irq_ref

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes default sticky mode across all vectors and clears FF state.
function std_irq_ref::new(string name = "std_irq_ref");
  super.new(name);
  for (int unsigned i = 32'd0; i < N; i++) begin
    m_src_mode[i] = STD_IRQ_STICKY_W1C;
  end
  reset();
endfunction : new

// Sets per-vector source capture mode when idx is in range.
function void std_irq_ref::set_src_mode(
  int unsigned       idx,
  std_irq_src_mode_e mode
);
  if (idx >= N) begin
    uvm_report_error("STD_IRQ_CFG",
      $sformatf("[%s] set_src_mode: idx %0d out of range N=%0d", get_name(), idx, N),
      UVM_NONE);
    return;
  end
  m_src_mode[idx] = mode;
  if (mode == STD_IRQ_LEVEL_RAW) begin
    m_sticky_q[idx] = 1'b0;
  end
endfunction : set_src_mode

// Sets capture mode across all N vectors.
function void std_irq_ref::set_all_src_modes(std_irq_src_mode_e mode);
  for (int unsigned i = 32'd0; i < N; i++) begin
    m_src_mode[i] = mode;
  end
  if (mode == STD_IRQ_LEVEL_RAW) begin
    m_sticky_q = '0;
  end
endfunction : set_all_src_modes

// Returns configured capture mode for vector idx.
function std_irq_src_mode_e std_irq_ref::get_src_mode(int unsigned idx);
  if (idx >= N) begin
    return STD_IRQ_STICKY_W1C;
  end
  return m_src_mode[idx];
endfunction : get_src_mode

// Sets same-cycle set-vs-clear race resolution priority.
function void std_irq_ref::set_race_prio(std_irq_race_prio_e prio);
  m_race_prio = prio;
endfunction : set_race_prio

// Returns active race resolution priority.
function std_irq_race_prio_e std_irq_ref::get_race_prio();
  return m_race_prio;
endfunction : get_race_prio

// Sets mask polarity (1 = active-high mask, 0 = active-high enable).
function void std_irq_ref::set_mask_active_high(bit active_high);
  m_mask_active_high = active_high;
endfunction : set_mask_active_high

// Returns configured mask polarity.
function bit std_irq_ref::get_mask_active_high();
  return m_mask_active_high;
endfunction : get_mask_active_high

// Sets irq_out aggregation / pulse mode.
function void std_irq_ref::set_out_mode(std_irq_out_mode_e mode);
  m_out_mode = mode;
endfunction : set_out_mode

// Returns configured irq_out mode.
function std_irq_out_mode_e std_irq_ref::get_out_mode();
  return m_out_mode;
endfunction : get_out_mode

// Returns current latched sticky flip-flop vector.
function std_irq_ref::vec_t std_irq_ref::get_sticky_state();
  return m_sticky_q;
endfunction : get_sticky_state

// Clears registered state to post-reset zeros while preserving configuration.
function void std_irq_ref::reset();
  m_sticky_q       = '0;
  m_prev_pending_q = '0;
  m_irq_out_q      = 1'b0;
  m_last_status    = '0;
  m_last_pending   = '0;
  m_last_irq_out   = 1'b0;
endfunction : reset

// Computes current-cycle expected status, pending, and irq_out without mutation.
function void std_irq_ref::predict(
  input  vec_t hw_set,
  input  vec_t irq_mask,
  output vec_t exp_status,
  output vec_t exp_pending,
  output logic exp_irq_out
);
  vec_t clean_mask;
  vec_t eff_en;

  for (int unsigned i = 32'd0; i < N; i++) begin
    clean_mask[i] = (irq_mask[i] === 1'b1) ? 1'b1 : 1'b0;
    if (m_src_mode[i] == STD_IRQ_LEVEL_RAW) begin
      exp_status[i] = (hw_set[i] === 1'b1) ? 1'b1 : 1'b0;
    end else begin
      exp_status[i] = m_sticky_q[i];
    end
  end

  eff_en      = m_mask_active_high ? ~clean_mask : clean_mask;
  exp_pending = exp_status & eff_en;

  if (m_out_mode == STD_IRQ_OUT_LEVEL_REG) begin
    exp_irq_out = m_irq_out_q;
  end else if (m_out_mode == STD_IRQ_OUT_PULSE_NEW) begin
    exp_irq_out = ((exp_pending & ~m_prev_pending_q) != '0);
  end else begin
    exp_irq_out = (exp_pending != '0);
  end
endfunction : predict

// Predicts cycle t outputs and advances internal flip-flops for cycle t+1.
function void std_irq_ref::step(
  input  vec_t hw_set,
  input  vec_t sw_w1c_vec,
  input  vec_t sw_w1s_vec,
  input  vec_t irq_mask,
  output vec_t exp_status,
  output vec_t exp_pending,
  output logic exp_irq_out
);
  predict(hw_set, irq_mask, exp_status, exp_pending, exp_irq_out);

  for (int unsigned i = 32'd0; i < N; i++) begin
    if (m_src_mode[i] == STD_IRQ_LEVEL_RAW) begin
      m_sticky_q[i] = 1'b0;
    end else begin
      bit set_i;
      bit clr_i;
      set_i = (hw_set[i] === 1'b1) || (sw_w1s_vec[i] === 1'b1);
      clr_i = (sw_w1c_vec[i] === 1'b1);
      if (m_race_prio == STD_IRQ_HW_SET_WINS) begin
        m_sticky_q[i] = (m_sticky_q[i] & ~clr_i) | set_i;
      end else begin
        m_sticky_q[i] = (m_sticky_q[i] | set_i) & ~clr_i;
      end
    end
  end

  m_prev_pending_q = exp_pending;
  m_irq_out_q      = (exp_pending != '0);
  m_last_status    = exp_status;
  m_last_pending   = exp_pending;
  m_last_irq_out   = exp_irq_out;
endfunction : step

`endif // STD_IRQ_REF_SVH
