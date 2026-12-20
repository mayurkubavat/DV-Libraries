//------------------------------------------------------------------------------
// CLASS: std_perf_flushable
//
// Abstract base class for probes that stage per-cycle counts in SystemVerilog
// and flush them additively to the C core on demand.
//
// CONTRACT:
//   * [probe.flush] <flush> pushes accumulated counts since the prior flush to
//     the C core and zeroes local accumulators so repeated flushes are exact.
//   * [probe.clear] <clear> discards unpushed local counts without recording
//     them (used by warm-up resets).
//------------------------------------------------------------------------------
`ifndef STD_PERF_FLUSHABLE_SVH
`define STD_PERF_FLUSHABLE_SVH

// Abstract interface for SV-side probe accumulators.
virtual class std_perf_flushable;

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Construct a <std_perf_flushable> hook.
  //----------------------------------------------------------------------------
  function new();
  endfunction : new

  //----------------------------------------------------------------------------
  // Function: flush
  //
  // Push accumulated SV counts to the C core and reset local counters.
  //----------------------------------------------------------------------------
  pure virtual function void flush();

  //----------------------------------------------------------------------------
  // Function: clear
  //
  // Drop accumulated SV counts without pushing them to the C core.
  //----------------------------------------------------------------------------
  pure virtual function void clear();

endclass : std_perf_flushable

`endif // STD_PERF_FLUSHABLE_SVH
