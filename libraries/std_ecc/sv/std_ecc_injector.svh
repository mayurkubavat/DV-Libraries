//------------------------------------------------------------------------------
//
// CLASS: std_ecc_injector
//
// Parameterized ECC fault injector supporting directed single-bit flips,
// directed double-bit flips, and deterministic parts-per-million (`ce_rate_ppm`,
// `ue_rate_ppm`) random injection across `{ecc, data}`.
//
// Example:
//| std_ecc_injector #(64, 8) inj = std_ecc_injector#(64, 8)::type_id::create("inj");
//| inj.set_seed(32'hC0DE_1234);
//| inj.set_rates(32'd50_000, 32'd10_000);
//| inj.apply_rates(clean_d, clean_e, noisy_d, noisy_e);
//
// CONTRACT
//   * [inj.index] Indexes the `(DATA_W + ECC_W)`-bit codeword uniformly:
//     `0 .. DATA_W-1` flips `data[cw_bit_idx]` and `DATA_W .. DATA_W+ECC_W-1`
//     flips `ecc[cw_bit_idx - DATA_W]`.
//   * [inj.bounds] Reports `STD_ECC_INJ_IDX` `UVM_ERROR` on out-of-range bit
//     indices or duplicate `idx0 == idx1` in <inject_double_bit>, leaving
//     `out_data` and `out_ecc` uncorrupted.
//   * [inj.rates] <apply_rates> uses an internal deterministic xorshift32 PRNG
//     seeded via <set_seed> to inject double-bit errors at `ue_rate_ppm` and
//     single-bit errors at `ce_rate_ppm` (parts per `1_000_000`), updating
//     `ce_injected`, `ue_injected`, and `words_processed`.
//
//------------------------------------------------------------------------------

`ifndef STD_ECC_INJECTOR_SVH
`define STD_ECC_INJECTOR_SVH

//------------------------------------------------------------------------------
// Class: std_ecc_injector
//
// Directed and probabilistic single/double-bit codeword fault injector.
//------------------------------------------------------------------------------
class std_ecc_injector #(
  int unsigned DATA_W = 32'd64,
  int unsigned ECC_W  = 32'd8
) extends uvm_object;

  `uvm_object_param_utils(std_ecc_injector #(DATA_W, ECC_W))

  localparam int unsigned TOTAL_W = DATA_W + ECC_W;

  typedef logic [DATA_W-1:0] data_t;
  typedef logic [ECC_W-1:0]  ecc_t;

  const static string type_name = "std_ecc_injector";

  protected int unsigned     m_ce_rate_ppm     = 32'd0;
  protected int unsigned     m_ue_rate_ppm     = 32'd0;
  protected int unsigned     m_rng_state       = 32'h1ACE_B00C;
  protected longint unsigned m_ce_injected     = 64'd0;
  protected longint unsigned m_ue_injected     = 64'd0;
  protected longint unsigned m_words_processed = 64'd0;

  // Function: new
  //
  // Creates an ECC fault injector named ~name~ with zero default error rates.
  extern function new(string name = "std_ecc_injector");

  // Function: get_type_name
  //
  // Returns the canonical class type name `"std_ecc_injector"`.
  virtual function string get_type_name();
    return type_name;
  endfunction : get_type_name

  // Function: set_seed
  //
  // Seeds the internal xorshift32 PRNG used by <apply_rates>.
  extern virtual function void set_seed(int unsigned seed);

  // Function: set_rates
  //
  // Configures single-bit (~ce_ppm~) and double-bit (~ue_ppm~) error rates in
  // parts per million (`ce_ppm + ue_ppm <= 1_000_000`).
  extern virtual function void set_rates(
    int unsigned ce_ppm,
    int unsigned ue_ppm
  );

  // Function: get_ce_rate_ppm
  //
  // Returns the configured single-bit error injection rate in PPM.
  extern virtual function int unsigned get_ce_rate_ppm();

  // Function: get_ue_rate_ppm
  //
  // Returns the configured double-bit error injection rate in PPM.
  extern virtual function int unsigned get_ue_rate_ppm();

  // Function: reset_stats
  //
  // Clears `ce_injected`, `ue_injected`, and `words_processed` counters to `0`.
  extern virtual function void reset_stats();

  // Function: get_ce_injected
  //
  // Returns cumulative single-bit errors injected since creation or reset.
  extern virtual function longint unsigned get_ce_injected();

  // Function: get_ue_injected
  //
  // Returns cumulative double-bit errors injected since creation or reset.
  extern virtual function longint unsigned get_ue_injected();

  // Function: get_words_processed
  //
  // Returns cumulative codewords evaluated by <apply_rates>.
  extern virtual function longint unsigned get_words_processed();

  // Function: inject_single_bit
  //
  // Flips bit ~cw_bit_idx~ (`0 .. DATA_W-1` in ~data~, `DATA_W .. TOTAL_W-1` in
  // ~ecc~) and increments `ce_injected`.
  extern virtual function void inject_single_bit(
    input  data_t       data,
    input  ecc_t        ecc,
    input  int unsigned cw_bit_idx,
    output data_t       out_data,
    output ecc_t        out_ecc
  );

  // Function: inject_double_bit
  //
  // Flips distinct codeword bits ~idx0~ and ~idx1~ across `{ecc, data}` and
  // increments `ue_injected`.
  extern virtual function void inject_double_bit(
    input  data_t       data,
    input  ecc_t        ecc,
    input  int unsigned idx0,
    input  int unsigned idx1,
    output data_t       out_data,
    output ecc_t        out_ecc
  );

  // Function: apply_rates
  //
  // Probabilistically injects a UE (`ue_rate_ppm`), CE (`ce_rate_ppm`), or no
  // error onto `(data, ecc)` using the internal deterministic PRNG.
  extern virtual function void apply_rates(
    input  data_t data,
    input  ecc_t  ecc,
    output data_t out_data,
    output ecc_t  out_ecc
  );

  extern protected function int unsigned m_next_rand();
  extern protected function void m_flip_bit(
    inout data_t       d,
    inout ecc_t        e,
    input int unsigned idx
  );

endclass : std_ecc_injector

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes injector rates, PRNG state, and counters.
function std_ecc_injector::new(string name = "std_ecc_injector");
  super.new(name);
endfunction : new

// Seeds internal xorshift32 PRNG (substituting non-zero constant if seed == 0).
function void std_ecc_injector::set_seed(int unsigned seed);
  m_rng_state = (seed == 32'd0) ? 32'h1ACE_B00C : seed;
endfunction : set_seed

// Configures PPM injection rates after validating sum <= 1_000_000.
function void std_ecc_injector::set_rates(
  int unsigned ce_ppm,
  int unsigned ue_ppm
);
  if ((ce_ppm + ue_ppm) > 32'd1_000_000) begin
    uvm_report_error("STD_ECC_CFG",
      $sformatf("[%s] ce_ppm (%0d) + ue_ppm (%0d) exceeds 1_000_000",
        get_name(), ce_ppm, ue_ppm),
      UVM_NONE, `__FILE__, `__LINE__);
    return;
  end
  m_ce_rate_ppm = ce_ppm;
  m_ue_rate_ppm = ue_ppm;
endfunction : set_rates

// Returns configured single-bit error rate in PPM.
function int unsigned std_ecc_injector::get_ce_rate_ppm();
  return m_ce_rate_ppm;
endfunction : get_ce_rate_ppm

// Returns configured double-bit error rate in PPM.
function int unsigned std_ecc_injector::get_ue_rate_ppm();
  return m_ue_rate_ppm;
endfunction : get_ue_rate_ppm

// Resets telemetry counters.
function void std_ecc_injector::reset_stats();
  m_ce_injected     = 64'd0;
  m_ue_injected     = 64'd0;
  m_words_processed = 64'd0;
endfunction : reset_stats

// Returns cumulative single-bit error injections.
function longint unsigned std_ecc_injector::get_ce_injected();
  return m_ce_injected;
endfunction : get_ce_injected

// Returns cumulative double-bit error injections.
function longint unsigned std_ecc_injector::get_ue_injected();
  return m_ue_injected;
endfunction : get_ue_injected

// Returns cumulative words processed by apply_rates.
function longint unsigned std_ecc_injector::get_words_processed();
  return m_words_processed;
endfunction : get_words_processed

// Advances xorshift32 PRNG and returns next 32-bit unsigned value.
function int unsigned std_ecc_injector::m_next_rand();
  int unsigned x;
  x = m_rng_state;
  x ^= (x << 32'd13);
  x ^= (x >> 32'd17);
  x ^= (x << 32'd5);
  m_rng_state = (x == 32'd0) ? 32'h1ACE_B00C : x;
  return m_rng_state;
endfunction : m_next_rand

// Flips one codeword bit in d (0..DATA_W-1) or e (DATA_W..TOTAL_W-1).
function void std_ecc_injector::m_flip_bit(
  inout data_t       d,
  inout ecc_t        e,
  input int unsigned idx
);
  if (idx < DATA_W) begin
    d[idx] = ~d[idx];
  end else begin
    int unsigned e_idx;
    e_idx    = idx - DATA_W;
    e[e_idx] = ~e[e_idx];
  end
endfunction : m_flip_bit

// Flips single codeword bit cw_bit_idx and records CE injection.
function void std_ecc_injector::inject_single_bit(
  input  data_t       data,
  input  ecc_t        ecc,
  input  int unsigned cw_bit_idx,
  output data_t       out_data,
  output ecc_t        out_ecc
);
  out_data = data;
  out_ecc  = ecc;
  if (cw_bit_idx >= TOTAL_W) begin
    uvm_report_error("STD_ECC_INJ_IDX",
      $sformatf("[%s] cw_bit_idx=%0d out of range 0..%0d",
        get_name(), cw_bit_idx, TOTAL_W - 32'd1),
      UVM_NONE, `__FILE__, `__LINE__);
    return;
  end
  m_flip_bit(out_data, out_ecc, cw_bit_idx);
  m_ce_injected++;
endfunction : inject_single_bit

// Flips two distinct codeword bits idx0 and idx1 and records UE injection.
function void std_ecc_injector::inject_double_bit(
  input  data_t       data,
  input  ecc_t        ecc,
  input  int unsigned idx0,
  input  int unsigned idx1,
  output data_t       out_data,
  output ecc_t        out_ecc
);
  out_data = data;
  out_ecc  = ecc;
  if ((idx0 >= TOTAL_W) || (idx1 >= TOTAL_W) || (idx0 == idx1)) begin
    uvm_report_error("STD_ECC_INJ_IDX",
      $sformatf("[%s] Invalid double-bit indices idx0=%0d idx1=%0d (range 0..%0d)",
        get_name(), idx0, idx1, TOTAL_W - 32'd1),
      UVM_NONE, `__FILE__, `__LINE__);
    return;
  end
  m_flip_bit(out_data, out_ecc, idx0);
  m_flip_bit(out_data, out_ecc, idx1);
  m_ue_injected++;
endfunction : inject_double_bit

// Applies configured PPM CE/UE error rates using deterministic xorshift32 PRNG.
function void std_ecc_injector::apply_rates(
  input  data_t data,
  input  ecc_t  ecc,
  output data_t out_data,
  output ecc_t  out_ecc
);
  int unsigned roll;
  m_words_processed++;
  roll = m_next_rand() % 32'd1_000_000;
  if (roll < m_ue_rate_ppm) begin
    int unsigned idx0;
    int unsigned off;
    int unsigned idx1;
    idx0 = m_next_rand() % TOTAL_W;
    off  = 32'd1 + (m_next_rand() % (TOTAL_W - 32'd1));
    idx1 = (idx0 + off) % TOTAL_W;
    inject_double_bit(data, ecc, idx0, idx1, out_data, out_ecc);
  end else if (roll < (m_ue_rate_ppm + m_ce_rate_ppm)) begin
    int unsigned idx0;
    idx0 = m_next_rand() % TOTAL_W;
    inject_single_bit(data, ecc, idx0, out_data, out_ecc);
  end else begin
    out_data = data;
    out_ecc  = ecc;
  end
endfunction : apply_rates

`endif // STD_ECC_INJECTOR_SVH
