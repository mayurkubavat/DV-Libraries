//------------------------------------------------------------------------------
//
// FILE: std_rv_types.svh
//
// Shared role, bubble-insertion, and backpressure-responder enumerations plus
// normative CONTRACT clauses for <std_rv_pkg>.
//
// CONTRACT
//   * [rv.role] <std_rv_agent> operates as an active source (`STD_RV_SOURCE`),
//     an active sink (`STD_RV_SINK`), or a passive observer (`STD_RV_PASSIVE`)
//     over a parameterized <std_rv_if #(T)> virtual interface.
//   * [rv.source] <std_rv_source_driver> drives `valid <= 1'b0` whenever
//     `rst_n !== 1'b1`, inserts idle gap cycles according to `bubble_mode` or
//     per-item `pre_bubbles`, holds `valid` and `data` strictly stable while
//     `valid && !ready` out of reset, and aborts any in-flight beat cleanly on
//     warm `!rst_n` without hanging the UVM sequencer.
//   * [rv.sink] <std_rv_sink_driver> drives `ready <= 1'b0` whenever
//     `rst_n !== 1'b1` and modulates `ready` out of reset per `ready_mode`
//     (`STD_RV_ALWAYS_READY`, `STD_RV_RANDOM_READY`, `STD_RV_PERIODIC_STALL`,
//     or `STD_RV_LONG_STALL`).
//   * [rv.mon] <std_rv_monitor> passively observes `@(posedge clk)`, publishes
//     a cloned/fresh <std_rv_item #(T)> on `ap` for each accepted beat
//     (`rst_n === 1'b1 && valid === 1'b1 && ready === 1'b1`), and optionally
//     calls `std_uvm_heartbeat::ping(this, "std_rv beat")` when
//     `ping_heartbeat_en` is set.
//   * [rv.checks] When `checks_en` is set out of reset (`rst_n === 1'b1`),
//     <std_rv_monitor> reports `STD_RV_STABLE` if `valid` drops or `data`
//     mutates after a stalled cycle (`valid && !ready`), `STD_RV_X` on X/Z on
//     `valid` or `ready` (or `data` while `valid === 1'b1`), and
//     `STD_RV_MAX_STALL` if consecutive `valid && !ready` cycles exceed
//     `max_stall_cycles` (`> 0`). All pending stall state clears on `!rst_n`.
//
//------------------------------------------------------------------------------

`ifndef STD_RV_TYPES_SVH
`define STD_RV_TYPES_SVH

// Parameter: STD_RV_CFG_FIELD
//
// Canonical `uvm_config_db` field name used across <std_rv_pkg> components.
localparam string STD_RV_CFG_FIELD = "cfg";

// Enum: std_rv_role_e
//
// Selects the structural role of a <std_rv_agent> instance on the bus.
//
//   STD_RV_SOURCE  - Active transmitter driving `valid` and `data`.
//   STD_RV_SINK    - Active receiver driving `ready` backpressure.
//   STD_RV_PASSIVE - Monitor-only observer driving zero interface signals.
typedef enum logic [1:0] {
  STD_RV_SOURCE  = 2'd0,
  STD_RV_SINK    = 2'd1,
  STD_RV_PASSIVE = 2'd2
} std_rv_role_e;

// Enum: std_rv_bubble_mode_e
//
// Controls inter-beat idle bubble insertion in <std_rv_source_driver>.
//
//   STD_RV_ZERO_GAP    - Back-to-back transfers unless `item.pre_bubbles > 0`.
//   STD_RV_RANDOM_GAP  - Uniform random bubbles in `[min_gap, max_gap]`.
//   STD_RV_BURST_STALL - Full-rate burst of `stall_period` beats followed by
//                        `stall_len` idle bubble cycles.
typedef enum logic [1:0] {
  STD_RV_ZERO_GAP    = 2'd0,
  STD_RV_RANDOM_GAP  = 2'd1,
  STD_RV_BURST_STALL = 2'd2
} std_rv_bubble_mode_e;

// Enum: std_rv_ready_mode_e
//
// Controls `ready` backpressure generation in <std_rv_sink_driver>.
//
//   STD_RV_ALWAYS_READY   - Holds `ready == 1'b1` on every post-reset cycle.
//   STD_RV_RANDOM_READY   - Drives `ready == 1'b1` with `ready_high_pct`% probability.
//   STD_RV_PERIODIC_STALL - Alternates `stall_period` ready cycles with
//                           `stall_len` stall cycles.
//   STD_RV_LONG_STALL     - Sustains `stall_len` low-ready cycles first to fill
//                           upstream skid buffers, then accepts for `stall_period` cycles.
typedef enum logic [1:0] {
  STD_RV_ALWAYS_READY   = 2'd0,
  STD_RV_RANDOM_READY   = 2'd1,
  STD_RV_PERIODIC_STALL = 2'd2,
  STD_RV_LONG_STALL     = 2'd3
} std_rv_ready_mode_e;

`endif // STD_RV_TYPES_SVH
