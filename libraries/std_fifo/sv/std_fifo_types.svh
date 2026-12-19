//------------------------------------------------------------------------------
//
// FILE: std_fifo_types.svh
//
// Synchronous FIFO read-latency mode enumerations, cumulative telemetry
// records, and normative CONTRACT specification for <std_fifo_pkg>.
//
// CONTRACT
//   * [fifo.mode] <std_fifo_mode_e> selects between `STD_FIFO_FWFT`
//     (combinational head/bypass `pop_data` valid on the accepted `pop` cycle)
//     and `STD_FIFO_REGISTERED` (`pop_data` valid 1 cycle after an accepted
//     `pop`, canceled if `rst_n === 1'b0` asserts on that following cycle).
//   * [fifo.item] <std_fifo_item #(T)> carries `data`, `push_cycle`,
//     `pop_cycle`, `residency_cycles`, and `was_bypass` and implements
//     `do_copy`, `do_compare` (`===` on `data`), and `convert2string` without
//     `uvm_field_*` macros.
//   * [fifo.ref] <std_fifo_ref #(T, DEPTH)> maintains the golden FIFO queue,
//     entry `push_cycle` timestamps, modulo-`DEPTH` write/read pointer wrap
//     counters, configurable `afull_thresh` / `aempty_thresh`, simultaneous
//     `allow_full_push_pop`, and cut-through `allow_empty_bypass`.
//   * [fifo.checks] <std_fifo_monitor #(T, DEPTH)> reports `UVM_ERROR`
//     under `STD_FIFO_OVERFLOW`, `STD_FIFO_UNDERFLOW`, `STD_FIFO_FLAG_MISMATCH`,
//     `STD_FIFO_DATA_MISMATCH`, and end-of-test `STD_FIFO_EOT_LEAK`.
//   * [fifo.report] <std_fifo_monitor #(T, DEPTH)> broadcasts a
//     <std_fifo_item #(T)> on `ap` for every completed pop and logs cumulative
//     <std_fifo_stat_t> telemetry in `report_phase` under ID `"STD_FIFO"`.
//
//------------------------------------------------------------------------------

`ifndef STD_FIFO_TYPES_SVH
`define STD_FIFO_TYPES_SVH

typedef int unsigned     std_fifo_u32_t;
typedef longint unsigned std_fifo_u64_t;

// Enum: std_fifo_mode_e
//
// Read-data latency mode for <std_fifo_monitor>.
//
//   STD_FIFO_FWFT       - First-word fall-through (`pop_data` valid on the
//                         accepted `pop` cycle, including empty bypass).
//   STD_FIFO_REGISTERED - Registered read (`pop_data` valid 1 cycle after an
//                         accepted `pop`).
typedef enum logic {
  STD_FIFO_FWFT       = 1'b0,
  STD_FIFO_REGISTERED = 1'b1
} std_fifo_mode_e;

// Struct: std_fifo_stat_t
//
// Cumulative transaction, occupancy, corner-case, and pointer-wrap telemetry
// maintained by <std_fifo_monitor>.
typedef struct {
  longint unsigned pushes;
  longint unsigned pops;
  int unsigned     peak_occupancy;
  longint unsigned full_cycles;
  longint unsigned empty_cycles;
  longint unsigned sim_push_pop_full_hits;
  longint unsigned empty_bypass_hits;
  longint unsigned wrap_hits;
} std_fifo_stat_t;

`endif // STD_FIFO_TYPES_SVH
