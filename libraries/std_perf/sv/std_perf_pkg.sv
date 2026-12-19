//------------------------------------------------------------------------------
// Package: std_perf_pkg
//
// Standard RTL simulation performance measurement, SLA budget checking, live
// watchdogs, cycle attribution, and offline JSON/Perfetto trace generation.
//
// CONTRACT:
//   * Time is represented in signed 64-bit ticks (<std_perf_time>). When a
//     <std_perf_timebase> module is bound, ticks equal reference clock cycles;
//     otherwise ticks equal ~$time~ in this package's timeunit (1ns).
//   * Every call accepting a timestamp takes ~at~ as its final argument, where
//     ~-1~ resolves to <std_perf_time::now>.
//   * Nothing is recorded while <std_perf::roi> is ~0~ or a metric is disabled.
//   * Library misuse and failed SLA checks route through <std_perf_msg> and
//     never silently pass or crash simulation.
//------------------------------------------------------------------------------
`ifndef STD_PERF_PKG_SV
`define STD_PERF_PKG_SV

package std_perf_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  `include "std_perf_dpi.svh"
  `include "std_perf_msg.svh"
  `include "std_perf_time.svh"
  `include "std_perf_cfg.svh"
  `include "std_perf_metric.svh"
  `include "std_perf_hist.svh"
  `include "std_perf_span.svh"
  `include "std_perf_rate.svh"
  `include "std_perf_gauge.svh"
  `include "std_perf_bins.svh"
  `include "std_perf_counter.svh"
  `include "std_perf_ratio.svh"
  `include "std_perf_lhist.svh"
  `include "std_perf_lspan.svh"
  `include "std_perf_flushable.svh"
  `include "std_perf_checker.svh"
  `include "std_perf_registry.svh"
  `include "std_perf_snapshot.svh"
  `include "std_perf_region.svh"
  `include "std_perf_watch.svh"
  `include "std_perf.svh"
  `include "std_perf_txn_open.svh"
  `include "std_perf_txn.svh"
  `include "std_perf_bw.svh"
  `include "std_perf_util.svh"
  `include "std_perf_credit_pool.svh"
  `include "std_perf_qos.svh"

endpackage : std_perf_pkg

`endif // STD_PERF_PKG_SV
