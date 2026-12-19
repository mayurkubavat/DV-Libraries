//------------------------------------------------------------------------------
//
// CLASS: std_sram_monitor
//
// Passive UVM protocol and data-integrity monitor for synchronous `1RW`,
// `1R1W`, and `2RW` SRAM macros connected via
// <std_sram_if #(ADDR_W, DATA_W, STRB_W)>. Pairs cycle-accurate pipelined read
// checking with an internal or shared <std_mem_model #(DATA_W, STRB_W)>,
// broadcasts transactions on `ap`, and logs utilization/hazard telemetry under
// `STD_MEM` in `report_phase`.
//
// Example:
//| std_sram_monitor #(10, 64) mon;
//| mon = std_sram_monitor #(10, 64)::type_id::create("mon", this);
//| mon.set_sram_type(STD_SRAM_1R1W);
//| mon.set_hazard_policy(STD_SRAM_WRITE_FIRST);
//| mon.set_read_latency(32'd2);
//
// CONTRACT
//   * [mon.ctrl_x] Reports `STD_SRAM_CTRL_X` `UVM_ERROR` out of reset when
//     `m_x_inject` is set or `$isunknown` holds on `a_en`, `b_en`, or active
//     `we`, `addr`, or write `wstrb`.
//   * [mon.port_role] Reports `STD_SRAM_PORT_ROLE` `UVM_ERROR` on `b_en === 1`
//     in `STD_SRAM_1RW`, or `a_we === 0` / `b_we === 1` in `STD_SRAM_1R1W`
//     (`Port A = write`, `Port B = read`).
//   * [mon.ww_collision] Reports `STD_SRAM_WW_COLLISION` `UVM_ERROR` in
//     `STD_SRAM_2RW` when both ports write the same `addr` on the same cycle
//     with overlapping strobes (`(a_wstrb & b_wstrb) != '0`).
//   * [mon.rw_hazard] Tracks same-cycle same-address cross-port R+W hazards:
//     reports `STD_SRAM_RW_HAZARD` `UVM_ERROR` under `STD_SRAM_HAZARD_ERROR`,
//     queues pre-write data under `STD_SRAM_READ_FIRST`, and queues byte-merged
//     post-write data under `STD_SRAM_WRITE_FIRST`.
//   * [mon.uninit] Reports `STD_SRAM_UNINIT_RD` `UVM_ERROR` when reading a word
//     with `valid_mask != '1` while `m_check_uninit_read` is enabled and the
//     backing model uses `STD_MEM_INIT_UNINIT`.
//   * [mon.rdata] Flushes in-flight read pipeline stages on `rst_n === 1'b0`
//     and reports `STD_SRAM_DATA_MISMATCH` `UVM_ERROR` when `a_rdata`/`b_rdata`
//     at `issue_cycle + read_latency` disagrees on any valid byte lane.
//   * [mon.ap] Broadcasts <std_mem_item #(ADDR_W, DATA_W, STRB_W)> on `ap` for
//     accepted writes and retired reads, and logs summary metrics in
//     `report_phase` under `STD_MEM`.
//
//------------------------------------------------------------------------------

`ifndef STD_SRAM_MONITOR_SVH
`define STD_SRAM_MONITOR_SVH

//------------------------------------------------------------------------------
// Class: std_sram_monitor
//
// Passive UVM synchronous SRAM protocol, hazard, and data-integrity monitor.
//------------------------------------------------------------------------------
class std_sram_monitor #(
  int unsigned ADDR_W = 32'd12,
  int unsigned DATA_W = 32'd64,
  int unsigned STRB_W = (DATA_W / 32'd8)
) extends uvm_monitor;

  `uvm_component_param_utils(std_sram_monitor #(ADDR_W, DATA_W, STRB_W))

  typedef virtual std_sram_if #(ADDR_W, DATA_W, STRB_W) vif_t;
  typedef std_mem_model #(DATA_W, STRB_W)               mem_model_t;
  typedef std_mem_item #(ADDR_W, DATA_W, STRB_W)        item_t;

  typedef struct {
    longint unsigned   due_cycle;
    bit                port_b;
    logic [ADDR_W-1:0] addr;
    logic [DATA_W-1:0] exp_data;
    logic [STRB_W-1:0] exp_valid;
    bit                is_poison;
  } m_rd_pend_t;

  virtual std_sram_if #(ADDR_W, DATA_W, STRB_W) vif;
  uvm_analysis_port #(item_t) ap;

  protected mem_model_t       m_mem;
  protected std_sram_type_e   m_sram_type         = STD_SRAM_1RW;
  protected std_sram_hazard_e m_hazard_policy     = STD_SRAM_HAZARD_ERROR;
  protected int unsigned      m_read_latency      = 32'd1;
  protected bit               m_enabled           = 1'b1;
  protected bit               m_check_uninit_read = 1'b1;
  protected bit               m_x_inject          = 1'b0;
  protected bit               m_in_rst_seen       = 1'b0;
  protected longint unsigned  m_cycle             = 64'd0;
  protected int unsigned      m_reset_count       = 32'd0;
  protected int unsigned      m_error_count       = 32'd0;
  protected std_sram_stat_t   m_stats;
  protected m_rd_pend_t       m_rd_pipe[$];

  // Function: new
  //
  // Creates a synchronous SRAM monitor component under ~parent~ with a fresh
  // internal <std_mem_model #(DATA_W, STRB_W)>.
  extern function new(
    string        name   = "std_sram_monitor",
    uvm_component parent = null
  );

  // Function: build_phase
  //
  // Constructs `ap` and resolves `vif` from `uvm_config_db` when not preset.
  extern virtual function void build_phase(uvm_phase phase);

  // Task: run_phase
  //
  // Passively samples `vif` on every `@(posedge vif.clk)` and runs SRAM checks.
  extern virtual task run_phase(uvm_phase phase);

  // Function: report_phase
  //
  // Emits a single-line SRAM verification summary under `STD_MEM`.
  extern virtual function void report_phase(uvm_phase phase);

  // Function: set_vif
  //
  // Binds virtual interface handle ~v~ directly to this monitor.
  extern virtual function void set_vif(vif_t v);

  // Function: set_enabled
  //
  // Enables or disables sampling and flushes pending read pipelines on disable.
  extern virtual function void set_enabled(bit en);

  // Function: get_mem_model
  //
  // Returns the backing <std_mem_model #(DATA_W, STRB_W)> handle.
  extern virtual function mem_model_t get_mem_model();

  // Function: set_mem_model
  //
  // Attaches external or shared memory model ~mem_m~ (must be non-null).
  extern virtual function void set_mem_model(mem_model_t mem_m);

  // Function: set_sram_type
  //
  // Configures port topology (`STD_SRAM_1RW`, `STD_SRAM_1R1W`, `STD_SRAM_2RW`).
  extern virtual function void set_sram_type(std_sram_type_e sram_type);

  // Function: set_hazard_policy
  //
  // Configures cross-port read/write hazard resolution ~policy~.
  extern virtual function void set_hazard_policy(std_sram_hazard_e policy);

  // Function: set_read_latency
  //
  // Configures synchronous read response pipeline latency ~lat~ (`>= 1` cycle).
  extern virtual function void set_read_latency(int unsigned lat = 32'd1);

  // Function: set_check_uninit_read
  //
  // Enables or disables `STD_SRAM_UNINIT_RD` reporting under `INIT_UNINIT`.
  extern virtual function void set_check_uninit_read(bit en = 1'b1);

  // Function: set_x_inject
  //
  // Injects synthetic unknown control status for 2-state simulator fault tests.
  extern virtual function void set_x_inject(bit ctrl_x);

  // Function: get_stats
  //
  // Returns cumulative <std_sram_stat_t> transaction and hazard counters.
  extern virtual function std_sram_stat_t get_stats();

  // Function: get_error_count
  //
  // Returns cumulative protocol and data-mismatch error count.
  extern virtual function int unsigned get_error_count();

  // Function: get_reset_count
  //
  // Returns the number of active-low reset episodes observed on `vif.rst_n`.
  extern virtual function int unsigned get_reset_count();

  extern protected virtual function void m_handle_reset();
  extern protected virtual function void m_retire_reads();
  extern protected virtual function bit  m_has_ctrl_x();
  extern protected virtual function void m_filter_roles(
    inout bit a_active,
    inout bit b_active
  );
  extern protected virtual function void m_commit_writes(bit a_wr, bit b_wr);
  extern protected virtual function void m_commit_reads(bit a_rd, bit b_rd);
  extern protected virtual function bit  m_check_hazards(
    bit a_wr,
    bit a_rd,
    bit b_wr,
    bit b_rd,
    bit same_addr
  );
  extern protected virtual function void m_dispatch_ops(
    bit a_active,
    bit b_active
  );
  extern protected virtual function void m_sample_active();
  extern protected virtual function void m_exec_write(
    bit                port_b,
    logic [ADDR_W-1:0] addr,
    logic [DATA_W-1:0] wdata,
    logic [STRB_W-1:0] wstrb
  );
  extern protected virtual function void m_exec_read(
    bit                port_b,
    logic [ADDR_W-1:0] addr
  );
  extern protected virtual function void m_report_err(string id, string msg);

endclass : std_sram_monitor

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes telemetry counters and default sparse backing memory model.
function std_sram_monitor::new(
  string        name   = "std_sram_monitor",
  uvm_component parent = null
);
  super.new(name, parent);
  m_stats = '{writes: 64'd0, reads: 64'd0, hazards_seen: 64'd0,
              uninit_reads: 64'd0, poison_reads: 64'd0};
  m_mem   = mem_model_t::type_id::create("m_mem");
endfunction : new

// Constructs analysis port and resolves vif from uvm_config_db if needed.
function void std_sram_monitor::build_phase(uvm_phase phase);
  vif_t cfg_vif;
  super.build_phase(phase);
  ap = new("ap", this);
  if ((vif == null) && uvm_config_db#(vif_t)::get(this, "", "vif", cfg_vif)) begin
    vif = cfg_vif;
  end
endfunction : build_phase

// Binds virtual interface handle.
function void std_sram_monitor::set_vif(vif_t v);
  vif = v;
endfunction : set_vif

// Enables or disables monitor and flushes pending reads on disable.
function void std_sram_monitor::set_enabled(bit en);
  m_enabled = en;
  if (!en) begin
    m_rd_pipe.delete();
  end
endfunction : set_enabled

// Returns active memory model handle.
function std_sram_monitor::mem_model_t std_sram_monitor::get_mem_model();
  return m_mem;
endfunction : get_mem_model

// Replaces backing memory model handle when non-null.
function void std_sram_monitor::set_mem_model(mem_model_t mem_m);
  if (mem_m != null) begin
    m_mem = mem_m;
  end
endfunction : set_mem_model

// Sets SRAM port topology mode.
function void std_sram_monitor::set_sram_type(std_sram_type_e sram_type);
  m_sram_type = sram_type;
endfunction : set_sram_type

// Sets cross-port read/write hazard policy.
function void std_sram_monitor::set_hazard_policy(std_sram_hazard_e policy);
  m_hazard_policy = policy;
endfunction : set_hazard_policy

// Sets synchronous read latency (>= 1 cycle).
function void std_sram_monitor::set_read_latency(int unsigned lat = 32'd1);
  m_read_latency = (lat > 32'd0) ? lat : 32'd1;
endfunction : set_read_latency

// Configures uninitialized-read error reporting enable.
function void std_sram_monitor::set_check_uninit_read(bit en = 1'b1);
  m_check_uninit_read = en;
endfunction : set_check_uninit_read

// Sets or clears synthetic X-injection flag.
function void std_sram_monitor::set_x_inject(bit ctrl_x);
  m_x_inject = ctrl_x;
endfunction : set_x_inject

// Returns cumulative telemetry record.
function std_sram_stat_t std_sram_monitor::get_stats();
  return m_stats;
endfunction : get_stats

// Returns cumulative protocol/data error count.
function int unsigned std_sram_monitor::get_error_count();
  return m_error_count;
endfunction : get_error_count

// Returns observed reset episode count.
function int unsigned std_sram_monitor::get_reset_count();
  return m_reset_count;
endfunction : get_reset_count

// Increments error counter and emits UVM_ERROR with id.
function void std_sram_monitor::m_report_err(string id, string msg);
  m_error_count++;
  uvm_report_error(id, msg, UVM_NONE, `__FILE__, `__LINE__);
endfunction : m_report_err

// Flushes pending read pipeline stages during active-low reset.
function void std_sram_monitor::m_handle_reset();
  if (!m_in_rst_seen) begin
    m_reset_count++;
    m_in_rst_seen = 1'b1;
  end
  m_rd_pipe.delete();
endfunction : m_handle_reset

// Retires due pipelined reads, checks rdata, and broadcasts read items.
function void std_sram_monitor::m_retire_reads();
  int idx;
  idx = 0;
  while (idx < m_rd_pipe.size()) begin
    if (m_rd_pipe[idx].due_cycle == m_cycle) begin
      m_rd_pend_t        pend;
      logic [DATA_W-1:0] act_rdata;
      bit                mismatch;
      item_t             item;

      pend      = m_rd_pipe[idx];
      m_rd_pipe.delete(idx);
      act_rdata = pend.port_b ? vif.b_rdata : vif.a_rdata;
      mismatch  = 1'b0;

      for (int unsigned b = 32'd0; b < STRB_W; b++) begin
        if ((pend.exp_valid[b] === 1'b1) &&
            (act_rdata[(b * 32'd8) +: 32'd8] !==
             pend.exp_data[(b * 32'd8) +: 32'd8])) begin
          mismatch = 1'b1;
        end
      end

      if (mismatch) begin
        m_report_err("STD_SRAM_DATA_MISMATCH",
          $sformatf("[%s] Port %s rdata mismatch addr='h%0h cyc=%0d act='h%0h exp='h%0h",
            get_full_name(), pend.port_b ? "B" : "A", pend.addr, m_cycle,
            act_rdata, pend.exp_data));
      end

      item = item_t::type_id::create("item");
      item.set_beat(.wr(1'b0), .pb(pend.port_b), .a(pend.addr), .d(act_rdata),
                    .s(pend.exp_valid), .psn(pend.is_poison), .cyc(m_cycle));
      ap.write(item);
    end else begin
      idx++;
    end
  end
endfunction : m_retire_reads

// Evaluates unknown checks on port enables and active command controls.
function bit std_sram_monitor::m_has_ctrl_x();
  bit a_bad;
  bit b_bad;
  a_bad = (vif.a_en === 1'b1) &&
          ($isunknown(vif.a_we) || $isunknown(vif.a_addr) ||
           ((vif.a_we === 1'b1) && $isunknown(vif.a_wstrb)));
  b_bad = (vif.b_en === 1'b1) &&
          ($isunknown(vif.b_we) || $isunknown(vif.b_addr) ||
           ((vif.b_we === 1'b1) && $isunknown(vif.b_wstrb)));
  return m_x_inject || $isunknown(vif.a_en) || $isunknown(vif.b_en) ||
         a_bad || b_bad;
endfunction : m_has_ctrl_x

// Enforces STD_SRAM_1RW and STD_SRAM_1R1W port-role constraints.
function void std_sram_monitor::m_filter_roles(
  inout bit a_active,
  inout bit b_active
);
  if ((m_sram_type == STD_SRAM_1RW) && b_active) begin
    m_report_err("STD_SRAM_PORT_ROLE",
      $sformatf("[%s] Illegal Port B enable in STD_SRAM_1RW at cycle %0d",
        get_full_name(), m_cycle));
    b_active = 1'b0;
  end else if (m_sram_type == STD_SRAM_1R1W) begin
    if (a_active && (vif.a_we === 1'b0)) begin
      m_report_err("STD_SRAM_PORT_ROLE",
        $sformatf("[%s] Illegal Port A read in STD_SRAM_1R1W at cycle %0d",
          get_full_name(), m_cycle));
      a_active = 1'b0;
    end
    if (b_active && (vif.b_we === 1'b1)) begin
      m_report_err("STD_SRAM_PORT_ROLE",
        $sformatf("[%s] Illegal Port B write in STD_SRAM_1R1W at cycle %0d",
          get_full_name(), m_cycle));
      b_active = 1'b0;
    end
  end
endfunction : m_filter_roles

// Commits active Port A and Port B write operations.
function void std_sram_monitor::m_commit_writes(bit a_wr, bit b_wr);
  if (a_wr) begin
    m_exec_write(1'b0, vif.a_addr, vif.a_wdata, vif.a_wstrb);
  end
  if (b_wr) begin
    m_exec_write(1'b1, vif.b_addr, vif.b_wdata, vif.b_wstrb);
  end
endfunction : m_commit_writes

// Commits active Port A and Port B read operations.
function void std_sram_monitor::m_commit_reads(bit a_rd, bit b_rd);
  if (a_rd) begin
    m_exec_read(1'b0, vif.a_addr);
  end
  if (b_rd) begin
    m_exec_read(1'b1, vif.b_addr);
  end
endfunction : m_commit_reads

// Commits one write to backing memory model and broadcasts write item on ap.
function void std_sram_monitor::m_exec_write(
  bit                port_b,
  logic [ADDR_W-1:0] addr,
  logic [DATA_W-1:0] wdata,
  logic [STRB_W-1:0] wstrb
);
  item_t item;
  m_mem.write(std_mem_addr_t'(addr), wdata, wstrb, 1'b0);
  m_stats.writes++;
  item = item_t::type_id::create("item");
  item.set_beat(.wr(1'b1), .pb(port_b), .a(addr), .d(wdata),
                .s(wstrb), .psn(1'b0), .cyc(m_cycle));
  ap.write(item);
endfunction : m_exec_write

// Queries backing memory model for one read, checks uninit, and queues response.
function void std_sram_monitor::m_exec_read(
  bit                port_b,
  logic [ADDR_W-1:0] addr
);
  logic [DATA_W-1:0] exp_data;
  logic [STRB_W-1:0] valid_mask;
  bit                poison;
  m_rd_pend_t        pend;

  m_mem.read(std_mem_addr_t'(addr), exp_data, valid_mask, poison);
  m_stats.reads++;
  if (poison) begin
    m_stats.poison_reads++;
  end
  if ((m_mem.get_init_policy() == STD_MEM_INIT_UNINIT) && (valid_mask != '1)) begin
    m_stats.uninit_reads++;
    if (m_check_uninit_read) begin
      m_report_err("STD_SRAM_UNINIT_RD",
        $sformatf("[%s] Port %s uninit read (valid='h%0h) addr='h%0h cyc=%0d",
          get_full_name(), port_b ? "B" : "A", valid_mask, addr, m_cycle));
    end
  end

  pend = '{
    due_cycle: m_cycle + std_mem_addr_t'(m_read_latency),
    port_b:    port_b,
    addr:      addr,
    exp_data:  exp_data,
    exp_valid: valid_mask,
    is_poison: poison
  };
  m_rd_pipe.push_back(pend);
endfunction : m_exec_read

// Checks same-address write-write collision and read-write hazard rules.
function bit std_sram_monitor::m_check_hazards(
  bit a_wr,
  bit a_rd,
  bit b_wr,
  bit b_rd,
  bit same_addr
);
  if (!same_addr) begin
    return 1'b1;
  end
  if (a_wr && b_wr && ((vif.a_wstrb & vif.b_wstrb) != '0)) begin
    m_report_err("STD_SRAM_WW_COLLISION",
      $sformatf("[%s] Dual write collision addr='h%0h a_strb='h%0h b_strb='h%0h cyc=%0d",
        get_full_name(), vif.a_addr, vif.a_wstrb, vif.b_wstrb, m_cycle));
    return 1'b0;
  end
  if ((a_rd && b_wr) || (b_rd && a_wr)) begin
    m_stats.hazards_seen++;
    if (m_hazard_policy == STD_SRAM_HAZARD_ERROR) begin
      m_report_err("STD_SRAM_RW_HAZARD",
        $sformatf("[%s] Illegal same-cycle R+W hazard addr='h%0h cyc=%0d",
          get_full_name(), vif.a_addr, m_cycle));
      m_commit_writes(.a_wr(a_wr), .b_wr(b_wr));
      return 1'b0;
    end
  end
  return 1'b1;
endfunction : m_check_hazards

// Evaluates port directions, hazard checks, and read/write execution order.
function void std_sram_monitor::m_dispatch_ops(bit a_active, bit b_active);
  bit a_wr;
  bit a_rd;
  bit b_wr;
  bit b_rd;
  bit same_addr;

  a_wr      = a_active && (vif.a_we === 1'b1);
  a_rd      = a_active && (vif.a_we === 1'b0);
  b_wr      = b_active && (vif.b_we === 1'b1);
  b_rd      = b_active && (vif.b_we === 1'b0);
  same_addr = a_active && b_active && (vif.a_addr === vif.b_addr);

  if (!m_check_hazards(a_wr, a_rd, b_wr, b_rd, same_addr)) begin
    return;
  end

  if (m_hazard_policy == STD_SRAM_WRITE_FIRST) begin
    m_commit_writes(.a_wr(a_wr), .b_wr(b_wr));
    m_commit_reads(.a_rd(a_rd), .b_rd(b_rd));
  end else begin
    m_commit_reads(.a_rd(a_rd), .b_rd(b_rd));
    m_commit_writes(.a_wr(a_wr), .b_wr(b_wr));
  end
endfunction : m_dispatch_ops

// Runs retiring-read checks, control/role checks, and dispatches port ops.
function void std_sram_monitor::m_sample_active();
  bit a_active;
  bit b_active;

  m_in_rst_seen = 1'b0;
  m_retire_reads();

  if (m_has_ctrl_x()) begin
    m_report_err("STD_SRAM_CTRL_X",
      $sformatf("[%s] Unknown SRAM control signal (x_inject=%0b) at cycle %0d",
        get_full_name(), m_x_inject, m_cycle));
    return;
  end

  a_active = (vif.a_en === 1'b1);
  b_active = (vif.b_en === 1'b1);
  m_filter_roles(a_active, b_active);
  m_dispatch_ops(a_active, b_active);
endfunction : m_sample_active

// Samples vif on every rising clock edge.
task std_sram_monitor::run_phase(uvm_phase phase);
  super.run_phase(phase);
  if (vif == null) begin
    uvm_report_fatal("STD_SRAM_VIF",
      $sformatf("[%s] Null std_sram_if virtual interface handle", get_full_name()),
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
    end
  end
endtask : run_phase

// Logs SRAM verification telemetry summary under STD_MEM.
function void std_sram_monitor::report_phase(uvm_phase phase);
  super.report_phase(phase);
  if (uvm_report_enabled(UVM_LOW, UVM_INFO, "STD_MEM") == 0) begin
    return;
  end
  uvm_report_info("STD_MEM",
    $sformatf("[%s] SRAM Summary (type=%s hazard=%s lat=%0d resets=%0d errors=%0d)",
      get_full_name(), m_sram_type.name(), m_hazard_policy.name(),
      m_read_latency, m_reset_count, m_error_count),
    UVM_LOW, `__FILE__, `__LINE__);
  uvm_report_info("STD_MEM",
    $sformatf("  OPS | writes=%0d reads=%0d hazards=%0d uninit=%0d poison=%0d words=%0d",
      m_stats.writes, m_stats.reads, m_stats.hazards_seen,
      m_stats.uninit_reads, m_stats.poison_reads, m_mem.num_allocated_words()),
    UVM_LOW, `__FILE__, `__LINE__);
endfunction : report_phase

`endif // STD_SRAM_MONITOR_SVH
