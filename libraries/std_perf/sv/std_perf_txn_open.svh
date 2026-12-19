//------------------------------------------------------------------------------
// CLASS: std_perf_txn_open
//
// Internal in-flight transaction record owned by <std_perf_txn>.
//
// CONTRACT:
//   * Stores the bound latency span, per-stage spans, stage completion flags,
//     and optional bandwidth rate child captured at <std_perf_txn::start>.
//------------------------------------------------------------------------------
`ifndef STD_PERF_TXN_OPEN_SVH
`define STD_PERF_TXN_OPEN_SVH

// In-flight transaction descriptor for std_perf_txn.
class std_perf_txn_open;

  std_perf_span lat;
  std_perf_span st[$];
  bit           reached[$];
  std_perf_rate bw;

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Construct an empty in-flight transaction descriptor.
  //----------------------------------------------------------------------------
  function new();
  endfunction : new

endclass : std_perf_txn_open

`endif // STD_PERF_TXN_OPEN_SVH
