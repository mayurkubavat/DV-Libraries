//------------------------------------------------------------------------------
//
// CLASS: std_ecc_secded
//
// Parameterized systematic Extended Hamming SECDED encoder and decoder
// supporting any `(DATA_W, ECC_W)` satisfying
// `(1 << (ECC_W - 1)) >= (DATA_W + ECC_W)` (such as `(8,5)`, `(16,6)`,
// `(32,7)`, `(64,8)`, and `(128,9)`).
//
// Example:
//| logic [63:0] raw_d = 64'hCAFE_BABE_DEAD_BEEF;
//| logic [7:0]  ecc   = std_ecc_secded#(64, 8)::encode(raw_d);
//| logic [63:0] corr_d;
//| logic [7:0]  syn;
//| std_ecc_status_e st;
//| int err_pos;
//| std_ecc_secded#(64, 8)::decode(raw_d ^ 64'h1, ecc, corr_d, syn, st, err_pos);
//
// CONTRACT
//   * [secded.map] Places `ECC_W - 1` Hamming parity bits (`p = 0 .. ECC_W-2`)
//     at 1-based codeword positions `1 << p`, maps `DATA_W` data bits
//     (`d = 0 .. DATA_W-1`) in ascending order to non-power-of-two codeword
//     positions `3, 5, 6, 7, 9, ...`, and sets `ecc[ECC_W-1]` to the overall
//     even parity across all `DATA_W` data bits and `ECC_W - 1` Hamming bits.
//   * [secded.syn] Defines `syndrome = {overall_par, hamming_syn}`, where
//     `hamming_syn = raw_ecc[ECC_W-2:0] ^ encode_hamming(raw_data)` and
//     `overall_par = (^raw_data) ^ (^raw_ecc)`.
//   * [secded.decode] Classifies `(hamming_syn == '0, overall_par == 0)` as
//     `STD_ECC_NONE` (`err_bit_pos = -1`), `(hamming_syn == '0, overall_par == 1)`
//     as `STD_ECC_CE` on overall parity bit `err_bit_pos = DATA_W + ECC_W - 1`,
//     `(hamming_syn != '0, overall_par == 1)` within valid codeword bounds as
//     `STD_ECC_CE` (correcting `corr_data[d]` with `err_bit_pos = d`, or
//     reporting checkbit `err_bit_pos = DATA_W + p`), and all double-bit
//     (`hamming_syn != '0, overall_par == 0`) or out-of-range odd multi-bit
//     syndromes as `STD_ECC_UE` (`corr_data = raw_data`, `err_bit_pos = -1`).
//
//------------------------------------------------------------------------------

`ifndef STD_ECC_SECDED_SVH
`define STD_ECC_SECDED_SVH

//------------------------------------------------------------------------------
// Class: std_ecc_secded
//
// Systematic Extended Hamming SECDED codec (`uvm_object` and static API).
//------------------------------------------------------------------------------
class std_ecc_secded #(
  int unsigned DATA_W = 32'd64,
  int unsigned ECC_W  = 32'd8
) extends uvm_object;

  `uvm_object_param_utils(std_ecc_secded #(DATA_W, ECC_W))

  localparam int unsigned HAM_W = (ECC_W > 32'd1) ? (ECC_W - 32'd1) : 32'd1;

  typedef logic [DATA_W-1:0] data_t;
  typedef logic [ECC_W-1:0]  ecc_t;
  typedef logic [HAM_W-1:0]  ham_t;

  const static string type_name = "std_ecc_secded";

  // Function: new
  //
  // Creates a parameterized SECDED codec object named ~name~.
  extern function new(string name = "std_ecc_secded");

  // Function: get_type_name
  //
  // Returns the canonical class type name `"std_ecc_secded"`.
  virtual function string get_type_name();
    return type_name;
  endfunction : get_type_name

  // Function: is_valid_config
  //
  // Returns `1'b1` when `(DATA_W >= 1) && (ECC_W >= 3)` and
  // `(1 << (ECC_W - 1)) >= (DATA_W + ECC_W)`.
  extern static function bit is_valid_config();

  // Function: encode_hamming
  //
  // Computes the `ECC_W - 1` systematic Hamming parity checkbits for ~data~.
  extern static function ham_t encode_hamming(data_t data);

  // Function: encode
  //
  // Computes the `ECC_W`-bit Extended Hamming SECDED checkbits
  // `{overall_par, hamming_ecc}` for ~data~.
  extern static function ecc_t encode(data_t data);

  // Function: decode
  //
  // Decodes `(raw_data, raw_ecc)` into ~corr_data~, ~syndrome~, ~status~, and
  // ~err_bit_pos~ (`0 .. DATA_W-1` for data, `DATA_W .. DATA_W+ECC_W-1` for
  // checkbits, or `-1` for `STD_ECC_NONE` / `STD_ECC_UE`).
  extern static function void decode(
    input  data_t           raw_data,
    input  ecc_t            raw_ecc,
    output data_t           corr_data,
    output ecc_t            syndrome,
    output std_ecc_status_e status,
    output int              err_bit_pos
  );

endclass : std_ecc_secded

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Constructs SECDED codec uvm_object and validates parameter geometry.
function std_ecc_secded::new(string name = "std_ecc_secded");
  super.new(name);
  if (!is_valid_config()) begin
    uvm_report_error("STD_ECC_CFG",
      $sformatf("Invalid SECDED geometry DATA_W=%0d ECC_W=%0d", DATA_W, ECC_W),
      UVM_NONE, `__FILE__, `__LINE__);
  end
endfunction : new

// Checks Extended Hamming SECDED width inequality.
function bit std_ecc_secded::is_valid_config();
  longint unsigned cap;
  longint unsigned req;
  if ((DATA_W < 32'd1) || (ECC_W < 32'd3) || (ECC_W > 32'd31)) begin
    return 1'b0;
  end
  cap = 64'd1 << (ECC_W - 32'd1);
  req = longint'(DATA_W) + longint'(ECC_W);
  return (cap >= req);
endfunction : is_valid_config

// Maps DATA_W bits onto non-power-of-two 1-based positions and XORs checkbits.
function std_ecc_secded::ham_t std_ecc_secded::encode_hamming(data_t data);
  ham_t        ham;
  int unsigned d_idx;
  ham   = '0;
  d_idx = 32'd0;
  for (int unsigned pos = 32'd1; pos <= (DATA_W + ECC_W - 32'd1); pos++) begin
    if ((pos & (pos - 32'd1)) != 32'd0) begin
      if (d_idx < DATA_W) begin
        for (int unsigned p = 32'd0; p < HAM_W; p++) begin
          if (((pos >> p) & 32'd1) != 32'd0) begin
            ham[p] = ham[p] ^ data[d_idx];
          end
        end
        d_idx++;
      end
    end
  end
  return ham;
endfunction : encode_hamming

// Computes {overall_par, hamming_ecc} across DATA_W data bits.
function std_ecc_secded::ecc_t std_ecc_secded::encode(data_t data);
  ham_t ham;
  logic ov_par;
  ecc_t ecc;
  ham    = encode_hamming(data);
  ov_par = (^data) ^ (^ham);
  ecc    = {ov_par, ham};
  return ecc;
endfunction : encode

// Decodes raw_data and raw_ecc, correcting any single-bit error and flagging UE.
function void std_ecc_secded::decode(
  input  data_t           raw_data,
  input  ecc_t            raw_ecc,
  output data_t           corr_data,
  output ecc_t            syndrome,
  output std_ecc_status_e status,
  output int              err_bit_pos
);
  ham_t        exp_ham;
  ham_t        ham_syn;
  logic        overall_par;
  int unsigned syn_u;
  int unsigned d_idx;

  exp_ham     = encode_hamming(raw_data);
  ham_syn     = raw_ecc[HAM_W-1:0] ^ exp_ham;
  overall_par = (^raw_data) ^ (^raw_ecc);
  syndrome    = {overall_par, ham_syn};
  corr_data   = raw_data;
  err_bit_pos = -1;

  if ($isunknown(syndrome)) begin
    status = STD_ECC_UE;
    return;
  end

  if ((ham_syn == '0) && (overall_par == 1'b0)) begin
    status = STD_ECC_NONE;
    return;
  end

  if ((ham_syn == '0) && (overall_par == 1'b1)) begin
    status      = STD_ECC_CE;
    err_bit_pos = int'(DATA_W + ECC_W - 32'd1);
    return;
  end

  if ((ham_syn != '0) && (overall_par == 1'b0)) begin
    status = STD_ECC_UE;
    return;
  end

  syn_u = std_ecc_u32_t'(ham_syn);
  if ((syn_u & (syn_u - 32'd1)) == 32'd0) begin
    for (int unsigned p = 32'd0; p < HAM_W; p++) begin
      if ((32'd1 << p) == syn_u) begin
        status      = STD_ECC_CE;
        err_bit_pos = int'(DATA_W + p);
        return;
      end
    end
    status = STD_ECC_UE;
    return;
  end

  d_idx = 32'd0;
  for (int unsigned pos = 32'd1; pos <= (DATA_W + ECC_W - 32'd1); pos++) begin
    if ((pos & (pos - 32'd1)) != 32'd0) begin
      if (d_idx < DATA_W) begin
        if (pos == syn_u) begin
          corr_data[d_idx] = ~raw_data[d_idx];
          status           = STD_ECC_CE;
          err_bit_pos      = int'(d_idx);
          return;
        end
        d_idx++;
      end
    end
  end

  status = STD_ECC_UE;
endfunction : decode

`endif // STD_ECC_SECDED_SVH
