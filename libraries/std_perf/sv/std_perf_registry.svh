//------------------------------------------------------------------------------
// CLASS: std_perf_registry
//
// Static registry tracking active <std_perf_flushable> probe hooks and
// <std_perf_checker> end-of-test verifiers.
//
// CONTRACT:
//   * <flush_all>, <clear_all>, and <check_all> iterate registered objects in
//     deterministic registration order.
//------------------------------------------------------------------------------
`ifndef STD_PERF_REGISTRY_SVH
`define STD_PERF_REGISTRY_SVH

// Static callback registry for flushables and end-of-test checkers.
class std_perf_registry;

  static std_perf_flushable flushables[$] = '{};
  static std_perf_checker   checkers[$]   = '{};

  //----------------------------------------------------------------------------
  // Function: add_flushable
  //
  // Register probe hook ~f~ to be flushed on snapshots, polls, and finish.
  //----------------------------------------------------------------------------
  static function void add_flushable(std_perf_flushable f);
    flushables.push_back(f);
  endfunction : add_flushable

  //----------------------------------------------------------------------------
  // Function: add_checker
  //
  // Register verifier ~c~ to run during <std_perf::finish>.
  //----------------------------------------------------------------------------
  static function void add_checker(std_perf_checker c);
    checkers.push_back(c);
  endfunction : add_checker

  //----------------------------------------------------------------------------
  // Function: flush_all
  //
  // Flush every registered <std_perf_flushable> in registration order.
  //----------------------------------------------------------------------------
  static function void flush_all();
    foreach (flushables[i]) begin
      flushables[i].flush();
    end
  endfunction : flush_all

  //----------------------------------------------------------------------------
  // Function: clear_all
  //
  // Clear every registered <std_perf_flushable> without recording to C.
  //----------------------------------------------------------------------------
  static function void clear_all();
    foreach (flushables[i]) begin
      flushables[i].clear();
    end
  endfunction : clear_all

  //----------------------------------------------------------------------------
  // Function: check_all
  //
  // Run <std_perf_checker::final_check> on every registered checker.
  //----------------------------------------------------------------------------
  static function void check_all();
    foreach (checkers[i]) begin
      checkers[i].final_check();
    end
  endfunction : check_all

endclass : std_perf_registry

`endif // STD_PERF_REGISTRY_SVH
