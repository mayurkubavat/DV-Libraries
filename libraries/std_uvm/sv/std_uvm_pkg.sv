//------------------------------------------------------------------------------
//
// PACKAGE: std_uvm_pkg
//
// Reusable UVM testbench foundation providing heartbeat monitoring (<std_uvm_heartbeat>),
// sequential/parallel factory sequence execution (<std_uvm_sequence_runner>), virtual
// sequence base (<std_uvm_virtual_sequence>), abstract base environment (<std_uvm_env>),
// and abstract base test (<std_uvm_test>) with JSON run summaries.
//
// CONTRACT
//   * [base.hb] std_uvm_heartbeat wraps uvm_heartbeat with configure, ping, automatic
//     run-phase startup (+UVM_HEARTBEAT override), clean shutdown, and
//     STD_HB_TIMEOUT fatal diagnostics.
//   * [base.seq] std_uvm_sequence_runner executes +UVM_SEQUENCE specs supporting ';'
//     sequential chains and '|' parallel branches via uvm_factory.
//   * [base.vseq] std_uvm_virtual_sequence provides factory registration and ping_heartbeat.
//   * [base.env] std_uvm_env provides m_vsqr and get_default_sequencer.
//   * [base.test] std_uvm_test integrates config/plusarg checks, heartbeat,
//     drain time, sequence launching, and sim_summary.json reporting.
//
//------------------------------------------------------------------------------

package std_uvm_pkg;

  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_uvm_plusarg_pkg::*;
  import std_uvm_config_pkg::*;
  `include "uvm_macros.svh"

  `include "std_uvm_heartbeat.svh"
  `include "std_uvm_sequence_runner.svh"
  `include "std_uvm_virtual_sequence.svh"
  `include "std_uvm_env.svh"
  `include "std_uvm_test.svh"

endpackage : std_uvm_pkg
