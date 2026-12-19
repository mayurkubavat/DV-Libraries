//------------------------------------------------------------------------------
// CLASS: std_perf_checker
//
// Abstract base class for end-of-test performance verifiers (credit pool leak
// checks, QoS targets, attribution tree consistency, and watchdogs).
//
// CONTRACT:
//   * [finish.once] <std_perf::finish> invokes <final_check> once per
//     registered checker in registration order.
//------------------------------------------------------------------------------
`ifndef STD_PERF_CHECKER_SVH
`define STD_PERF_CHECKER_SVH

// Abstract interface for end-of-test verifiers.
virtual class std_perf_checker;

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Construct a <std_perf_checker>.
  //----------------------------------------------------------------------------
  function new();
  endfunction : new

  //----------------------------------------------------------------------------
  // Function: describe
  //
  // Return a human-readable summary of what this checker verifies.
  //----------------------------------------------------------------------------
  pure virtual function string describe();

  //----------------------------------------------------------------------------
  // Function: final_check
  //
  // Execute end-of-test verification and report through <std_perf_msg>.
  //----------------------------------------------------------------------------
  pure virtual function void final_check();

endclass : std_perf_checker

`endif // STD_PERF_CHECKER_SVH
