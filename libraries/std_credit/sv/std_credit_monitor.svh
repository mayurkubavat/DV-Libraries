//------------------------------------------------------------------------------
// File: std_credit_monitor.svh
// Project: std_credit
// Description: UVM component wrapper for automatic EOT credit check and report.
//------------------------------------------------------------------------------
//
// CLASS: std_credit_monitor
//
// UVM component that registers one or more <std_credit_pool> and
// <std_credit_vc_pool> instances, executes <std_credit_pool::check_eot> and
// <std_credit_vc_pool::check_eot> automatically during ~check_phase~, and emits
// a UVM credit utilization and vacuity summary table during ~report_phase~.
//
//| class my_env extends uvm_env;
//|   std_credit_monitor crd_mon;
//|   std_credit_pool    req_pool;
//|   virtual function void build_phase(uvm_phase phase);
//|     super.build_phase(phase);
//|     crd_mon = std_credit_monitor::type_id::create("crd_mon", this);
//|     req_pool = std_credit_pool::type_id::create("req_pool");
//|     req_pool.configure(16, 16, 2);
//|     crd_mon.register_pool(req_pool, 1'b1);
//|   endfunction
//| endclass
//
// CONTRACT
//   * [credit.mon_reg] <register_pool> and <register_vc_pool> attach credit
//     pool objects with per-pool ~require_exhaustion_witness~ policies.
//   * [credit.mon_check] <check_phase> calls ~super.check_phase(phase)~ and
//     runs ~check_eot~ on every registered pool.
//   * [credit.mon_report] <report_phase> calls ~super.report_phase(phase)~ and
//     logs a utilization and vacuity table through UVM reporting.
//------------------------------------------------------------------------------

`ifndef STD_CREDIT_MONITOR_SVH
`define STD_CREDIT_MONITOR_SVH

// Class: std_credit_monitor
//
// UVM component running automatic EOT credit checks and utilization reporting.
class std_credit_monitor extends uvm_component;
  `uvm_component_utils(std_credit_monitor)

  protected std_credit_pool    m_pools[$] = {};
  protected bit                m_pool_req_witness[$] = {};
  protected std_credit_vc_pool m_vc_pools[$] = {};
  protected bit                m_vc_req_witness[$] = {};

  // Function: new
  //
  // Creates a <std_credit_monitor> component instance under ~parent~.
  function new(string name = "std_credit_monitor", uvm_component parent = null);
    super.new(name, parent);
  endfunction : new

  // Function: register_pool
  //
  // Registers ~pool~ for automatic ~check_phase~ EOT verification and
  // ~report_phase~ utilization summary logging.
  extern virtual function void register_pool(std_credit_pool pool,
                                             bit require_exhaustion_witness = 1'b0);

  // Function: register_vc_pool
  //
  // Registers ~vc_pool~ for automatic ~check_phase~ EOT verification and
  // ~report_phase~ utilization summary logging.
  extern virtual function void register_vc_pool(std_credit_vc_pool vc_pool,
                                                bit require_exhaustion_witness = 1'b0);

  // Function: num_pools
  //
  // Returns the number of registered <std_credit_pool> instances.
  virtual function int unsigned num_pools();
    return std_credit_u32_t'(m_pools.size());
  endfunction : num_pools

  // Function: num_vc_pools
  //
  // Returns the number of registered <std_credit_vc_pool> instances.
  virtual function int unsigned num_vc_pools();
    return std_credit_u32_t'(m_vc_pools.size());
  endfunction : num_vc_pools

  // Function: check_phase
  //
  // Runs <std_credit_pool::check_eot> and <std_credit_vc_pool::check_eot> on
  // all registered pools after calling ~super.check_phase(phase)~.
  extern virtual function void check_phase(uvm_phase phase);

  // Function: report_phase
  //
  // Emits a UVM credit utilization and vacuity summary table for all registered
  // single-pool and multi-VC pool instances after ~super.report_phase(phase)~.
  extern virtual function void report_phase(uvm_phase phase);

endclass : std_credit_monitor

// Out-of-body implementation of std_credit_monitor::register_pool.
function void std_credit_monitor::register_pool(std_credit_pool pool,
                                                bit require_exhaustion_witness = 1'b0);
  if (pool == null) begin
    uvm_report_error("STD_CREDIT",
                     $sformatf("[%s] register_pool called with null pool handle",
                               get_full_name()),
                     UVM_NONE, `__FILE__, `__LINE__);
    return;
  end
  m_pools.push_back(pool);
  m_pool_req_witness.push_back(require_exhaustion_witness);
endfunction : register_pool

// Out-of-body implementation of std_credit_monitor::register_vc_pool.
function void std_credit_monitor::register_vc_pool(std_credit_vc_pool vc_pool,
                                                   bit require_exhaustion_witness = 1'b0);
  if (vc_pool == null) begin
    uvm_report_error("STD_CREDIT",
                     $sformatf("[%s] register_vc_pool called with null vc_pool handle",
                               get_full_name()),
                     UVM_NONE, `__FILE__, `__LINE__);
    return;
  end
  m_vc_pools.push_back(vc_pool);
  m_vc_req_witness.push_back(require_exhaustion_witness);
endfunction : register_vc_pool

// Out-of-body implementation of std_credit_monitor::check_phase.
function void std_credit_monitor::check_phase(uvm_phase phase);
  super.check_phase(phase);
  foreach (m_pools[i]) begin
    void'(m_pools[i].check_eot(m_pool_req_witness[i]));
  end
  foreach (m_vc_pools[i]) begin
    void'(m_vc_pools[i].check_eot(m_vc_req_witness[i]));
  end
endfunction : check_phase

// Out-of-body implementation of std_credit_monitor::report_phase.
function void std_credit_monitor::report_phase(uvm_phase phase);
  super.report_phase(phase);
  if ((m_pools.size() == 0) && (m_vc_pools.size() == 0)) begin
    return;
  end
  if (uvm_report_enabled(UVM_LOW, UVM_INFO, "STD_CREDIT") == 0) begin
    return;
  end

  uvm_report_info("STD_CREDIT",
    "Credit Utilization Summary [Pool | Max | Avail | InUse | MinAvail | Consumed | Returned | Errors | Vacuous]",
    UVM_LOW, `__FILE__, `__LINE__);

  foreach (m_pools[i]) begin
    std_credit_pool p;
    string vac_tag;
    string row_msg;
    p = m_pools[i];
    vac_tag = (p.min_avail_seen() == 32'd0) ? "NO" : "YES";
    row_msg = $sformatf(
      "  POOL %-18s | max=%4d av=%4d use=%4d min=%4d peak=%4d cons=%7d ret=%7d err=%3d vac=%s",
      p.get_name(), p.max_credits(), p.avail(), p.in_use(),
      p.min_avail_seen(), p.max_in_use_seen(),
      p.total_consumed(), p.total_returned(), p.error_count(), vac_tag);
    uvm_report_info("STD_CREDIT", row_msg, UVM_LOW, `__FILE__, `__LINE__);
  end

  foreach (m_vc_pools[i]) begin
    std_credit_vc_pool vp;
    string vac_tag;
    string row_msg;
    vp = m_vc_pools[i];
    vac_tag = (vp.min_avail_seen() == 32'd0) ? "NO" : "YES";
    row_msg = $sformatf(
      "  VCP  %-18s | vcs=%4d shr_max=%4d shr_av=%4d min_av=%4d cons=%7d ret=%7d err=%3d vac=%s",
      vp.get_name(), vp.num_vc(), vp.shared_max(), vp.shared_avail(),
      vp.min_avail_seen(), vp.total_consumed(), vp.total_returned(),
      vp.error_count(), vac_tag);
    uvm_report_info("STD_CREDIT", row_msg, UVM_LOW, `__FILE__, `__LINE__);
  end
endfunction : report_phase

`endif
