//------------------------------------------------------------------------------
// CLASS: std_perf_ratio
//
// Live derived ratio ~<num>.<num_stat> / <den>.<den_stat>~ evaluated on read
// (goodput, cache hit rate, IPC, retry fraction).
//
// CONTRACT:
//   * [ratio.zero] Evaluates to ~0.0~ when the denominator is ~0~; ~"num"~ and
//     ~"den"~ expose the underlying inputs. Referenced metrics may be created
//     after the ratio itself.
//------------------------------------------------------------------------------
`ifndef STD_PERF_RATIO_SVH
`define STD_PERF_RATIO_SVH

// Live derived ratio metric handle.
class std_perf_ratio extends std_perf_metric;

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Create ratio ~name~ computing ~num.num_stat / den.den_stat~ when read.
  //----------------------------------------------------------------------------
  function new(string name, string num, string num_stat, string den, string den_stat);
    super.new();
    bind_handle(name, std_perf_ratio_new(name, num, num_stat, den, den_stat));
  endfunction : new

  //----------------------------------------------------------------------------
  // Function: value
  //
  // Evaluate and return the current ratio (~0.0~ when denominator is ~0~).
  //----------------------------------------------------------------------------
  function real value();
    return stat("value");
  endfunction : value

endclass : std_perf_ratio

`endif // STD_PERF_RATIO_SVH
