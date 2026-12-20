//------------------------------------------------------------------------------
// Package: std_perf_uvm_pkg
//
// UVM integration layer for <std_perf_pkg>: parameterized analysis subscriber
// (<std_perf_subscriber>), phase-aware SLA/report component
// (<std_perf_component>), and UVM-event watchdog (<std_perf_watchdog>).
//
// Example:
//| rd_lat  = new("axi.rd");
//| req_sub = std_perf_subscriber#(axi_item)::type_id::create("req_sub", this);
//| req_sub.bind_txn(rd_lat, STD_PERF_UVM_START);
//| rsp_sub = std_perf_subscriber#(axi_item)::type_id::create("rsp_sub", this);
//| rsp_sub.bind_txn(rd_lat, STD_PERF_UVM_FINISH);
//| mon.ar_ap.connect(req_sub.analysis_export);
//| mon.r_ap.connect(rsp_sub.analysis_export);
//| perf    = std_perf_component::type_id::create("perf", this);
//
// CONTRACT:
//   * [uvm.sub] <std_perf_subscriber::write> dispatches each transaction ~t~
//     to its bound <std_perf_txn> according to ~role~:
//       - ~STD_PERF_UVM_START~    -> ~txn.start(t)~
//       - ~STD_PERF_UVM_STAGE~    -> ~txn.stage(t, stage_name)~
//       - ~STD_PERF_UVM_FINISH~   -> ~txn.finish(t)~
//       - ~STD_PERF_UVM_COMPLETE~ -> ~txn.start(t, t_start(t))~ followed by
//         ~txn.finish(t, t_end(t))~
//     Calling ~write~ before <std_perf_subscriber::bind_txn> reports an error.
//   * [uvm.config] <std_perf_component::build_phase> reads ~uvm_config_db~ keys
//     ~"perf_budget"~ (~string~), ~"perf_report"~ (~string~),
//     ~"perf_warn_only"~ (~bit~), and ~"perf_roi_phase"~ (~string~, default
//     ~""~); ~+PERF_*~ plusargs take precedence when both are supplied. When
//     ~roi_phase~ is non-empty (e.g. ~"main"~), <std_perf::start_measuring>
//     runs at the start of that phase, and <std_perf::finish> runs in
//     ~report_phase~.
//   * [uvm.watch] <std_perf_watchdog::on_fire> triggers the global
//     ~uvm_event~ named ~event_name~ via ~uvm_event_pool::get_global~.
//------------------------------------------------------------------------------
`ifndef STD_PERF_UVM_PKG_SV
`define STD_PERF_UVM_PKG_SV

`include "uvm_macros.svh"

package std_perf_uvm_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_perf_pkg::*;

  typedef enum int {
    STD_PERF_UVM_START    = 0,
    STD_PERF_UVM_STAGE    = 1,
    STD_PERF_UVM_FINISH   = 2,
    STD_PERF_UVM_COMPLETE = 3
  } std_perf_uvm_role_e;

  //----------------------------------------------------------------------------
  // CLASS: std_perf_subscriber
  //
  // Parameterized ~uvm_subscriber #(T)~ forwarding monitor analysis port writes
  // into a <std_perf_txn> tracker.
  //----------------------------------------------------------------------------
  class std_perf_subscriber #(type T = uvm_sequence_item) extends uvm_subscriber #(T);

    `uvm_component_param_utils(std_perf_subscriber #(T))

    std_perf_txn #(T)    txn;
    std_perf_uvm_role_e  role = STD_PERF_UVM_COMPLETE;
    string               stage_name;
    int unsigned         n_written;

    //--------------------------------------------------------------------------
    // Function: new
    //
    // Standard UVM component constructor.
    //--------------------------------------------------------------------------
    function new(string name = "std_perf_subscriber", uvm_component parent = null);
      super.new(name, parent);
    endfunction : new

    //--------------------------------------------------------------------------
    // Function: bind_txn
    //
    // Bind target tracker ~txn~, dispatch ~role~, and optional ~stage_name~.
    //--------------------------------------------------------------------------
    function void bind_txn(std_perf_txn #(T) txn, std_perf_uvm_role_e role, string stage_name = "");
      this.txn = txn;
      this.role = role;
      this.stage_name = stage_name;
    endfunction : bind_txn

    //--------------------------------------------------------------------------
    // Function: t_start
    //
    // Override for ~STD_PERF_UVM_COMPLETE~ role to extract start tick from ~t~.
    //--------------------------------------------------------------------------
    virtual function longint t_start(T t);
      return -1;
    endfunction : t_start

    //--------------------------------------------------------------------------
    // Function: t_end
    //
    // Override for ~STD_PERF_UVM_COMPLETE~ role to extract end tick from ~t~.
    //--------------------------------------------------------------------------
    virtual function longint t_end(T t);
      return -1;
    endfunction : t_end

    //--------------------------------------------------------------------------
    // Function: write
    //
    // Receive item ~t~ on ~analysis_export~ and forward to ~txn~ by ~role~.
    //--------------------------------------------------------------------------
    virtual function void write(T t);
      n_written++;
      if (txn == null) begin
        std_perf_msg::error("STD_PERF_UVM", {get_full_name(), ": write() before bind_txn()"});
        return;
      end
      case (role)
        STD_PERF_UVM_START: begin
          txn.start(t);
        end
        STD_PERF_UVM_STAGE: begin
          txn.stage(t, stage_name);
        end
        STD_PERF_UVM_FINISH: begin
          txn.finish(t);
        end
        STD_PERF_UVM_COMPLETE: begin
          txn.start(t, t_start(t));
          txn.finish(t, t_end(t));
        end
        default: begin
          txn.start(t, t_start(t));
          txn.finish(t, t_end(t));
        end
      endcase
    endfunction : write

  endclass : std_perf_subscriber

  //----------------------------------------------------------------------------
  // CLASS: std_perf_component
  //
  // UVM environment component reading ~"perf_budget"~, ~"perf_report"~,
  // ~"perf_warn_only"~, and ~"perf_roi_phase"~ from ~uvm_config_db~, starting
  // ROI measurement on ~roi_phase~, and running <std_perf::finish> in
  // ~report_phase~.
  //----------------------------------------------------------------------------
  class std_perf_component extends uvm_component;

    `uvm_component_utils(std_perf_component)

    string roi_phase = "";

    //--------------------------------------------------------------------------
    // Function: new
    //
    // Standard UVM component constructor.
    //--------------------------------------------------------------------------
    function new(string name = "std_perf_component", uvm_component parent = null);
      super.new(name, parent);
    endfunction : new

    //--------------------------------------------------------------------------
    // Function: build_phase
    //
    // Load ~+PERF_*~ plusargs and apply ~uvm_config_db~ fallbacks.
    //--------------------------------------------------------------------------
    extern virtual function void build_phase(uvm_phase phase);

    //--------------------------------------------------------------------------
    // Function: phase_started
    //
    // Invoke <std_perf::start_measuring> when ~phase.get_name() == roi_phase~.
    //--------------------------------------------------------------------------
    extern virtual function void phase_started(uvm_phase phase);

    //--------------------------------------------------------------------------
    // Function: report_phase
    //
    // Flush probes, evaluate SLA budgets, and emit configured reports.
    //--------------------------------------------------------------------------
    virtual function void report_phase(uvm_phase phase);
      super.report_phase(phase);
      std_perf::finish();
    endfunction : report_phase

  endclass : std_perf_component

  // Implementation of std_perf_component::build_phase.
  function void std_perf_component::build_phase(uvm_phase phase);
    string s;
    bit    b;
    super.build_phase(phase);
    std_perf_cfg::load();
    if (std_perf_cfg::budget_file == "") begin
      if (uvm_config_db#(string)::get(this, "", "perf_budget", s)) begin
        std_perf_cfg::budget_file = s;
      end
    end
    if (std_perf_cfg::report_file == "") begin
      if (uvm_config_db#(string)::get(this, "", "perf_report", s)) begin
        std_perf_cfg::report_file = s;
      end
    end
    if (uvm_config_db#(bit)::get(this, "", "perf_warn_only", b)) begin
      std_perf::budget_warn_only = b;
    end
    if (uvm_config_db#(string)::get(this, "", "perf_roi_phase", s)) begin
      roi_phase = s;
    end
  endfunction : build_phase

  // Implementation of std_perf_component::phase_started.
  function void std_perf_component::phase_started(uvm_phase phase);
    super.phase_started(phase);
    if (roi_phase != "" && phase.get_name() == roi_phase) begin
      std_perf_msg::info("STD_PERF_UVM", {"start_measuring at the start of ", roi_phase, "_phase"});
      std_perf::start_measuring();
    end
  endfunction : phase_started

  //----------------------------------------------------------------------------
  // CLASS: std_perf_watchdog
  //
  // Live <std_perf_watch> subclass that triggers a global ~uvm_event~ on fire
  // so sequences or scoreboards can synchronize on performance conditions.
  //----------------------------------------------------------------------------
  class std_perf_watchdog extends std_perf_watch;

    string event_name;

    //--------------------------------------------------------------------------
    // Function: new
    //
    // Construct a watchdog firing global ~uvm_event~ ~event_name~.
    //--------------------------------------------------------------------------
    function new(string event_name, string metric, string stat_name, std_perf_op_e op, real limit,
                 longint hold = 0, std_perf_action_e action = STD_PERF_ACT_ERROR, string why = "");
      super.new(metric, stat_name, op, limit, hold, action, why);
      this.event_name = event_name;
      std_perf::add_watch(this);
    endfunction : new

    //--------------------------------------------------------------------------
    // Function: on_fire
    //
    // Trigger global ~uvm_event~ ~event_name~ when watchdog fires.
    //--------------------------------------------------------------------------
    virtual function void on_fire(real value, longint t);
      uvm_event e = uvm_event_pool::get_global(event_name);
      e.trigger();
    endfunction : on_fire

  endclass : std_perf_watchdog

endpackage : std_perf_uvm_pkg

`endif // STD_PERF_UVM_PKG_SV
