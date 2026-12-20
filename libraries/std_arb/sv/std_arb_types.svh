//------------------------------------------------------------------------------
//
// FILE: std_arb_types.svh
//
// Arbitration policy enumerations, per-requester telemetry records, and
// CONTRACT specification for <std_arb_pkg>.
//
// CONTRACT
//   * [arb.policy] <std_arb_policy_e> defines three deterministic selection
//     policies: `STD_ARB_ROUND_ROBIN` (rotating priority pointer),
//     `STD_ARB_STRICT_PRI` (port `0` highest priority), and
//     `STD_ARB_WEIGHTED_RR` (per-port credit quota with round-robin tie-break).
//   * [arb.item] <std_arb_item #(N)> carries `req`, `gnt`, `winner_idx`, and
//     `cycle` for an accepted handshake and implements `do_copy`, `do_compare`,
//     and `convert2string` without `uvm_field_*` macros.
//   * [arb.ref] <std_arb_ref #(N)> predicts combinational grants via `predict`
//     without mutating state, updates pointer and quota state in `step` only
//     when `(exp_gnt != '0) && (ready === 1'b1)`, and restores initial pointer
//     and weights on `reset`.
//   * [arb.safety] <std_arb_monitor #(N)> checks one-hot grants
//     (`STD_ARB_MULTI_GNT`), unrequested grants (`STD_ARB_UNREQ_GNT`), optional
//     work conservation (`STD_ARB_IDLE_GNT`), per-requester starvation bounds
//     (`STD_ARB_STARVE`), and optional reference prediction
//     (`STD_ARB_POLICY_MISMATCH`).
//   * [arb.report] <std_arb_monitor #(N)> publishes accepted grants on `ap` and
//     logs a per-port grant share and max-wait summary table in `report_phase`.
//
//------------------------------------------------------------------------------

`ifndef STD_ARB_TYPES_SVH
`define STD_ARB_TYPES_SVH

typedef int unsigned std_arb_u32_t;

// Enum: std_arb_policy_e
//
// Deterministic arbitration policy selector for <std_arb_ref>.
//
//   STD_ARB_ROUND_ROBIN - Rotating pointer advancing to `(winner + 1) % N`.
//   STD_ARB_STRICT_PRI  - Fixed priority with index `0` highest priority.
//   STD_ARB_WEIGHTED_RR - Interleaved per-port weight quota round-robin.
typedef enum logic [1:0] {
  STD_ARB_ROUND_ROBIN = 2'd0,
  STD_ARB_STRICT_PRI  = 2'd1,
  STD_ARB_WEIGHTED_RR = 2'd2
} std_arb_policy_e;

// Struct: std_arb_port_stat_t
//
// Per-requester grant count, consecutive bypassed grant wait count, peak wait
// count, and starvation episode flag maintained by <std_arb_monitor>.
typedef struct {
  longint unsigned grants;
  int unsigned     cur_wait_grants;
  int unsigned     max_wait_grants;
  bit              starve_reported;
} std_arb_port_stat_t;

`endif // STD_ARB_TYPES_SVH
