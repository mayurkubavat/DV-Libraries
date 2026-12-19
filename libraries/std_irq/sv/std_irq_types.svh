//------------------------------------------------------------------------------
//
// FILE: std_irq_types.svh
//
// Interrupt source mode, W1C collision priority, output aggregation mode,
// analysis event enumerations, per-vector telemetry records, and CONTRACT
// specification for <std_irq_pkg>.
//
// CONTRACT
//   * [irq.src_mode] <std_irq_src_mode_e> selects per-vector behavior between
//     `STD_IRQ_STICKY_W1C` (registered flip-flop set by `hw_set` or `sw_w1s`
//     and cleared by `sw_w1c`, taking effect on cycle `t+1`) and
//     `STD_IRQ_LEVEL_RAW` (`status[i]` reflects live `hw_set[i]` on cycle `t`).
//   * [irq.race_prio] <std_irq_race_prio_e> governs same-cycle collisions
//     where `(hw_set[i] || sw_w1s[i]) && sw_w1c[i]` on a sticky vector:
//     `STD_IRQ_HW_SET_WINS` (`next = (status & ~clr) | set`, default hardware
//     safety rule preventing silent lost interrupts) vs `STD_IRQ_SW_CLR_WINS`
//     (`next = (status | set) & ~clr`).
//   * [irq.out_mode] <std_irq_out_mode_e> selects `irq_out` prediction among
//     `STD_IRQ_OUT_LEVEL_COMB` (`|pending`), `STD_IRQ_OUT_LEVEL_REG` (1-cycle
//     registered `|pending`), and `STD_IRQ_OUT_PULSE_NEW` (1-cycle MSI pulse
//     when `(pending & ~prev_pending) != '0`).
//   * [irq.item] <std_irq_item #(N)> carries `kind`, `vec_idx`, `status`,
//     `pending`, `irq_out`, `service_cycles`, and `cycle` without `uvm_field_*`
//     macros.
//   * [irq.checks] <std_irq_monitor #(N)> verifies unknown-free signals
//     (`STD_IRQ_CTRL_X`), dedicated W1C lost-interrupt race detection
//     (`STD_IRQ_RACE_LOST`), status accuracy (`STD_IRQ_STATUS_MISMATCH`),
//     masked pending accuracy (`STD_IRQ_PENDING_MISMATCH`), output aggregation
//     (`STD_IRQ_OUT_MISMATCH`), and bounded ISR latency
//     (`STD_IRQ_SERVICE_TIMEOUT`), logging per-vector telemetry under `STD_IRQ`.
//
//------------------------------------------------------------------------------

`ifndef STD_IRQ_TYPES_SVH
`define STD_IRQ_TYPES_SVH

typedef int unsigned std_irq_u32_t;

// Enum: std_irq_src_mode_e
//
// Per-vector interrupt status capture mode for <std_irq_ref>.
//
//   STD_IRQ_STICKY_W1C - Registered sticky flip-flop set by `hw_set`/`sw_w1s`
//                        and cleared by `sw_w1c` (visible on cycle `t+1`).
//   STD_IRQ_LEVEL_RAW  - Wire-through level mode (`status[i] == hw_set[i]`).
typedef enum logic [0:0] {
  STD_IRQ_STICKY_W1C = 1'b0,
  STD_IRQ_LEVEL_RAW  = 1'b1
} std_irq_src_mode_e;

// Enum: std_irq_race_prio_e
//
// Same-cycle set-vs-clear resolution rule for `STD_IRQ_STICKY_W1C` vectors.
//
//   STD_IRQ_HW_SET_WINS - `(status & ~clr) | set` so concurrent HW triggers on
//                         the cycle of SW `W1C` remain latched (default).
//   STD_IRQ_SW_CLR_WINS - `(status | set) & ~clr` where clear overrides set.
typedef enum logic [0:0] {
  STD_IRQ_HW_SET_WINS = 1'b0,
  STD_IRQ_SW_CLR_WINS = 1'b1
} std_irq_race_prio_e;

// Enum: std_irq_out_mode_e
//
// Aggregated `irq_out` generation mode modeled by <std_irq_ref>.
//
//   STD_IRQ_OUT_LEVEL_COMB - Combinational level OR (`irq_out == |pending`).
//   STD_IRQ_OUT_LEVEL_REG  - 1-cycle registered level OR of `pending`.
//   STD_IRQ_OUT_PULSE_NEW  - 1-cycle MSI pulse when `(pending & ~prev_pending) != '0`.
typedef enum logic [1:0] {
  STD_IRQ_OUT_LEVEL_COMB = 2'd0,
  STD_IRQ_OUT_LEVEL_REG  = 2'd1,
  STD_IRQ_OUT_PULSE_NEW  = 2'd2
} std_irq_out_mode_e;

// Enum: std_irq_event_e
//
// Observable interrupt lifecycle event classification carried by <std_irq_item>.
//
//   STD_IRQ_EV_ASSERT - Rising `pending[vec_idx]` assertion.
//   STD_IRQ_EV_CLEAR  - Software `W1C` clear strobe with measured `service_cycles`.
//   STD_IRQ_EV_RACE   - Same-cycle `hw_set[vec_idx] && sw_w1c` collision.
typedef enum logic [1:0] {
  STD_IRQ_EV_ASSERT = 2'd0,
  STD_IRQ_EV_CLEAR  = 2'd1,
  STD_IRQ_EV_RACE   = 2'd2
} std_irq_event_e;

// Struct: std_irq_vec_stat_t
//
// Per-vector hardware trigger count, software W1C clear count, same-cycle
// `hw_set`/`sw_w1c` collision count, active pending duration, peak ISR service
// latency, and timeout episode flag maintained by <std_irq_monitor>.
typedef struct {
  longint unsigned hw_sets;
  longint unsigned sw_clears;
  longint unsigned same_cycle_races;
  int unsigned     cur_pending_cycles;
  int unsigned     max_service_cycles;
  bit              timeout_reported;
} std_irq_vec_stat_t;

`endif // STD_IRQ_TYPES_SVH
