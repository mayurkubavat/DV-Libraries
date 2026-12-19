//------------------------------------------------------------------------------
//
// CLASS: std_ecc_monitor
//
// Passive UVM monitor for Extended Hamming SECDED decoders connected via
// <std_ecc_if #(DATA_W, ECC_W)>. Supports both combinational
// (`decode_latency == 0`) and pipelined (`decode_latency >= 1`) RTL decoders,
// checks decoded flags, syndromes, and corrected payloads against
// <std_ecc_secded #(DATA_W, ECC_W)>, broadcasts <std_ecc_item #(DATA_W, ECC_W)>
// transactions on `ap`, and logs a clean/CE/UE summary in `report_phase`.
//
// Example:
//| std_ecc_monitor #(64, 8) mon;
//| mon = std_ecc_monitor#(64, 8)::type_id::create("mon", this);
//| mon.set_vif(u_ecc_if);
//| mon.set_decode_latency(32'd1);
//
// CONTRACT
//   * [mon.x] Reports `STD_ECC_CTRL_X` `UVM_ERROR` out of reset when `valid` is
//     unknown, or when `valid === 1'b1` while `raw_data` or `raw_ecc` contains
//     unknown bits (or synthetic unknown flags are armed via <set_x_inject>).
//   * [mon.pipe] Captures `(raw_data, raw_ecc)` on every post-reset cycle with
//     `valid === 1'b1` and evaluates decoder outputs `decode_latency` cycles
//     later, flushing in-flight pipeline entries on `rst_n === 1'b0`.
//   * [mon.flags] Reports `STD_ECC_FLAG_MISMATCH` `UVM_ERROR` when
//     `vif.ce_flag !== (exp_status == STD_ECC_CE)` or
//     `vif.ue_flag !== (exp_status == STD_ECC_UE)`.
//   * [mon.syndrome] When `m_check_syndrome` is enabled (default `1'b1`),
//     reports `STD_ECC_SYNDROME_MISMATCH` `UVM_ERROR` when
//     `vif.syndrome !== exp_syndrome`.
//   * [mon.corr] When `exp_status inside {STD_ECC_NONE, STD_ECC_CE}`, reports
//     `STD_ECC_CORR_MISMATCH` `UVM_ERROR` when
//     `vif.corr_data !== exp_corr_data`.
//   * [mon.report] Broadcasts <std_ecc_item #(DATA_W, ECC_W)> on `ap` for every
//     completed decode and logs clean, CE, and UE counts under `STD_ECC` in
//     `report_phase`.
//
//------------------------------------------------------------------------------

`ifndef STD_ECC_MONITOR_SVH
`define STD_ECC_MONITOR_SVH

//------------------------------------------------------------------------------
// Class: std_ecc_monitor
//
// Passive UVM SECDED decoder checker, pipeline tracker, and telemetry monitor.
//------------------------------------------------------------------------------
class std_ecc_monitor #(
  int unsigned DATA_W = 32'd64,
  int unsigned ECC_W  = 32'd8
) extends uvm_monitor;

  `uvm_component_param_utils(std_ecc_monitor #(DATA_W, ECC_W))

  typedef virtual std_ecc_if #(DATA_W, ECC_W) vif_t;
  typedef std_ecc_item #(DATA_W, ECC_W)       item_t;
  typedef logic [DATA_W-1:0]                  data_t;
  typedef logic [ECC_W-1:0]                   ecc_t;

  typedef struct {
    data_t           raw_data;
    ecc_t            raw_ecc;
    longint unsigned due_cycle;
  } pipe_entry_t;

  virtual std_ecc_if #(DATA_W, ECC_W) vif;
  uvm_analysis_port #(item_t) ap;

  protected bit              m_enabled        = 1'b1;
  protected bit              m_check_syndrome = 1'b1;
  protected int unsigned     m_decode_latency = 32'd0;
  protected bit              m_inj_valid_x    = 1'b0;
  protected bit              m_inj_data_x     = 1'b0;
  protected bit              m_inj_ecc_x      = 1'b0;

  protected bit              m_in_rst_seen    = 1'b0;
  protected longint unsigned m_cycle          = 64'd0;
  protected longint unsigned m_total_count    = 64'd0;
  protected longint unsigned m_clean_count    = 64'd0;
  protected longint unsigned m_ce_count       = 64'd0;
  protected longint unsigned m_ue_count       = 64'd0;
  protected int unsigned     m_reset_count    = 32'd0;
  protected int unsigned     m_error_count    = 32'd0;
  protected pipe_entry_t     m_pipe_q[$];

  // Function: new
  //
  // Creates an ECC monitor component named ~name~ under ~parent~.
  extern function new(string name = "std_ecc_monitor", uvm_component parent = null);

  // Function: build_phase
  //
  // Constructs `ap` and resolves optional `vif` and `decode_latency` from
  // `uvm_config_db`.
  extern virtual function void build_phase(uvm_phase phase);

  // Task: run_phase
  //
  // Samples `vif` on `@(posedge vif.clk)` and runs SECDED checks.
  extern virtual task run_phase(uvm_phase phase);

  // Function: report_phase
  //
  // Logs clean, CE, UE, reset, and error counts under `STD_ECC`.
  extern virtual function void report_phase(uvm_phase phase);

  // Function: set_vif
  //
  // Binds virtual interface handle ~v~ directly to this monitor.
  extern virtual function void set_vif(vif_t v);

  // Function: set_enabled
  //
  // Enables or disables sampling and flushes pending pipeline entries when
  // disabled.
  extern virtual function void set_enabled(bit en);

  // Function: set_decode_latency
  //
  // Configures decoder pipeline latency in clock cycles (`0` combinational,
  // `>= 1` pipelined).
  extern virtual function void set_decode_latency(int unsigned latency);

  // Function: set_check_syndrome
  //
  // Enables or disables `STD_ECC_SYNDROME_MISMATCH` checking on `vif.syndrome`.
  extern virtual function void set_check_syndrome(bit en);

  // Function: set_x_inject
  //
  // Injects synthetic unknown conditions onto `valid`, `raw_data`, or `raw_ecc`
  // so two-state simulators can deterministically exercise `STD_ECC_CTRL_X`.
  extern virtual function void set_x_inject(
    bit valid_x,
    bit data_x,
    bit ecc_x
  );

  // Function: get_total_count
  //
  // Returns total decoded codewords checked out of reset.
  extern virtual function longint unsigned get_total_count();

  // Function: get_clean_count
  //
  // Returns total `STD_ECC_NONE` clean codewords observed.
  extern virtual function longint unsigned get_clean_count();

  // Function: get_ce_count
  //
  // Returns total `STD_ECC_CE` single-bit correctable codewords observed.
  extern virtual function longint unsigned get_ce_count();

  // Function: get_ue_count
  //
  // Returns total `STD_ECC_UE` uncorrectable codewords observed.
  extern virtual function longint unsigned get_ue_count();

  // Function: get_error_count
  //
  // Returns cumulative protocol and decode mismatch errors reported.
  extern virtual function int unsigned get_error_count();

  // Function: get_reset_count
  //
  // Returns observed active-low `rst_n === 1'b0` reset episode count.
  extern virtual function int unsigned get_reset_count();

  extern protected virtual function void m_handle_reset();
  extern protected virtual function void m_sample_active();
  extern protected virtual function void m_check_and_publish(
    data_t raw_d,
    ecc_t  raw_e
  );
  extern protected virtual function void m_report_err(string id, string msg);

endclass : std_ecc_monitor

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Constructs monitor instance.
function std_ecc_monitor::new(
  string        name   = "std_ecc_monitor",
  uvm_component parent = null
);
  super.new(name, parent);
endfunction : new

// Constructs analysis port and resolves optional config_db parameters.
function void std_ecc_monitor::build_phase(uvm_phase phase);
  vif_t        cfg_vif;
  int unsigned cfg_lat;
  bit          cfg_chk_syn;
  super.build_phase(phase);
  ap = new("ap", this);
  if (vif == null) begin
    if (uvm_config_db#(vif_t)::get(this, "", "vif", cfg_vif)) begin
      vif = cfg_vif;
    end
  end
  if (uvm_config_db#(int unsigned)::get(this, "", "decode_latency", cfg_lat)) begin
    m_decode_latency = cfg_lat;
  end
  if (uvm_config_db#(bit)::get(this, "", "check_syndrome", cfg_chk_syn)) begin
    m_check_syndrome = cfg_chk_syn;
  end
endfunction : build_phase

// Binds virtual interface handle.
function void std_ecc_monitor::set_vif(vif_t v);
  vif = v;
endfunction : set_vif

// Enables or disables monitor checking and flushes pipeline queue when off.
function void std_ecc_monitor::set_enabled(bit en);
  m_enabled = en;
  if (!en) begin
    m_pipe_q.delete();
  end
endfunction : set_enabled

// Sets pipeline latency in cycles and clears in-flight pipeline state.
function void std_ecc_monitor::set_decode_latency(int unsigned latency);
  m_decode_latency = latency;
  m_pipe_q.delete();
endfunction : set_decode_latency

// Configures optional syndrome comparison enable.
function void std_ecc_monitor::set_check_syndrome(bit en);
  m_check_syndrome = en;
endfunction : set_check_syndrome

// Arms or clears synthetic unknown injection flags for two-state testing.
function void std_ecc_monitor::set_x_inject(
  bit valid_x,
  bit data_x,
  bit ecc_x
);
  m_inj_valid_x = valid_x;
  m_inj_data_x  = data_x;
  m_inj_ecc_x   = ecc_x;
endfunction : set_x_inject

// Returns total checked codewords.
function longint unsigned std_ecc_monitor::get_total_count();
  return m_total_count;
endfunction : get_total_count

// Returns clean codeword count.
function longint unsigned std_ecc_monitor::get_clean_count();
  return m_clean_count;
endfunction : get_clean_count

// Returns single-bit correctable error codeword count.
function longint unsigned std_ecc_monitor::get_ce_count();
  return m_ce_count;
endfunction : get_ce_count

// Returns uncorrectable error codeword count.
function longint unsigned std_ecc_monitor::get_ue_count();
  return m_ue_count;
endfunction : get_ue_count

// Returns cumulative checker error count.
function int unsigned std_ecc_monitor::get_error_count();
  return m_error_count;
endfunction : get_error_count

// Returns observed active-low reset episode count.
function int unsigned std_ecc_monitor::get_reset_count();
  return m_reset_count;
endfunction : get_reset_count

// Increments error counter and emits UVM_ERROR.
function void std_ecc_monitor::m_report_err(string id, string msg);
  m_error_count++;
  uvm_report_error(id, msg, UVM_NONE, `__FILE__, `__LINE__);
endfunction : m_report_err

// Flushes pipeline queue and records reset episode on rst_n === 1'b0.
function void std_ecc_monitor::m_handle_reset();
  if (!m_in_rst_seen) begin
    m_reset_count++;
    m_in_rst_seen = 1'b1;
  end
  m_pipe_q.delete();
endfunction : m_handle_reset

// Compares vif outputs against std_ecc_secded and writes ap transaction.
function void std_ecc_monitor::m_check_and_publish(
  data_t raw_d,
  ecc_t  raw_e
);
  data_t           exp_corr;
  ecc_t            exp_syn;
  std_ecc_status_e exp_status;
  int              err_pos;
  logic            exp_ce;
  logic            exp_ue;
  item_t           item;

  std_ecc_secded#(DATA_W, ECC_W)::decode(
    raw_d, raw_e, exp_corr, exp_syn, exp_status, err_pos);

  exp_ce = (exp_status == STD_ECC_CE) ? 1'b1 : 1'b0;
  exp_ue = (exp_status == STD_ECC_UE) ? 1'b1 : 1'b0;

  if ((vif.ce_flag !== exp_ce) || (vif.ue_flag !== exp_ue)) begin
    m_report_err("STD_ECC_FLAG_MISMATCH",
      $sformatf("[%s] Flag mismatch at cycle %0d: act(ce=%b ue=%b) exp(ce=%b ue=%b status=%s) raw_d='h%0h raw_e='h%0h",
        get_full_name(), m_cycle, vif.ce_flag, vif.ue_flag,
        exp_ce, exp_ue, exp_status.name(), raw_d, raw_e));
  end

  if (m_check_syndrome && (vif.syndrome !== exp_syn)) begin
    m_report_err("STD_ECC_SYNDROME_MISMATCH",
      $sformatf("[%s] Syndrome mismatch at cycle %0d: act_syn='h%0h exp_syn='h%0h raw_d='h%0h raw_e='h%0h",
        get_full_name(), m_cycle, vif.syndrome, exp_syn, raw_d, raw_e));
  end

  if ((exp_status inside {STD_ECC_NONE, STD_ECC_CE}) &&
      (vif.corr_data !== exp_corr)) begin
    m_report_err("STD_ECC_CORR_MISMATCH",
      $sformatf("[%s] Corrected data mismatch at cycle %0d: act_corr='h%0h exp_corr='h%0h err_pos=%0d",
        get_full_name(), m_cycle, vif.corr_data, exp_corr, err_pos));
  end

  m_total_count++;
  if (exp_status == STD_ECC_NONE) begin
    m_clean_count++;
  end else if (exp_status == STD_ECC_CE) begin
    m_ce_count++;
  end else begin
    m_ue_count++;
  end

  item = item_t::type_id::create("item");
  item.populate(raw_d, raw_e, vif.corr_data, vif.syndrome, exp_status, m_cycle);
  ap.write(item);
endfunction : m_check_and_publish

// Retires due pipelined decodes, checks input X rules, and captures new beats.
function void std_ecc_monitor::m_sample_active();
  bit v_unk;
  bit d_unk;
  bit e_unk;

  m_in_rst_seen = 1'b0;

  while ((m_pipe_q.size() > 0) && (m_pipe_q[0].due_cycle == m_cycle)) begin
    pipe_entry_t due_e;
    due_e = m_pipe_q.pop_front();
    m_check_and_publish(due_e.raw_data, due_e.raw_ecc);
  end

  v_unk = $isunknown(vif.valid) || m_inj_valid_x;
  d_unk = $isunknown(vif.raw_data) || m_inj_data_x;
  e_unk = $isunknown(vif.raw_ecc) || m_inj_ecc_x;

  if (v_unk || ((vif.valid === 1'b1) && (d_unk || e_unk))) begin
    m_report_err("STD_ECC_CTRL_X",
      $sformatf("[%s] Unknown input at cycle %0d (valid_x=%0b data_x=%0b ecc_x=%0b)",
        get_full_name(), m_cycle, v_unk, d_unk, e_unk));
    return;
  end

  if (vif.valid === 1'b1) begin
    if (m_decode_latency == 32'd0) begin
      m_check_and_publish(vif.raw_data, vif.raw_ecc);
    end else begin
      pipe_entry_t enq_e;
      enq_e.raw_data  = vif.raw_data;
      enq_e.raw_ecc   = vif.raw_ecc;
      enq_e.due_cycle = m_cycle + longint'(m_decode_latency);
      m_pipe_q.push_back(enq_e);
    end
  end
endfunction : m_sample_active

// Passively samples vif on every positive clock edge.
task std_ecc_monitor::run_phase(uvm_phase phase);
  super.run_phase(phase);
  if (vif == null) begin
    uvm_report_fatal("STD_ECC_VIF",
      $sformatf("[%s] Null std_ecc_if virtual interface handle", get_full_name()),
      UVM_NONE, `__FILE__, `__LINE__);
    return;
  end
  forever begin
    @(posedge vif.clk);
    m_cycle++;
    if (!m_enabled) begin
      continue;
    end
    if (vif.rst_n === 1'b0) begin
      m_handle_reset();
    end else if (vif.rst_n === 1'b1) begin
      m_sample_active();
    end else begin
      m_pipe_q.delete();
    end
  end
endtask : run_phase

// Emits clean/CE/UE breakdown under STD_ECC at UVM_LOW verbosity.
function void std_ecc_monitor::report_phase(uvm_phase phase);
  super.report_phase(phase);
  if (uvm_report_enabled(UVM_LOW, UVM_INFO, "STD_ECC") == 0) begin
    return;
  end
  uvm_report_info("STD_ECC",
    $sformatf("[%s] ECC Summary (total=%0d clean=%0d ce=%0d ue=%0d resets=%0d errors=%0d)",
      get_full_name(), m_total_count, m_clean_count, m_ce_count, m_ue_count,
      m_reset_count, m_error_count),
    UVM_LOW, `__FILE__, `__LINE__);
endfunction : report_phase

`endif // STD_ECC_MONITOR_SVH
