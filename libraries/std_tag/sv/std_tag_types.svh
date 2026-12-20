//------------------------------------------------------------------------------
//
// FILE: std_tag_types.svh
//
// Shared tag identifier typedefs, retirement order policy enums, and CONTRACT
// specification for <std_tag_pkg>.
//
// CONTRACT
//   * [tag.pool_cap] <std_tag_pool #(WIDTH)> manages up to `NUM_TAGS = (1 <<
//     WIDTH)` tags (`0 .. max_active - 1`), enforcing `1 <= max_active <=
//     NUM_TAGS` and maintaining `active_count() + available_count() ==
//     max_active()`.
//   * [tag.pool_wait] <std_tag_pool::alloc> suspends on an internal class event
//     with zero per-cycle busy polling when `available_count() == 0` and wakes
//     immediately in the same time slot on <std_tag_pool::free> or
//     <std_tag_pool::reset>, or reports `STD_TAG_ALLOC_TIMEOUT` on timeout.
//   * [tag.pool_free] <std_tag_pool::free> rejects out-of-range or unallocated
//     tag IDs with `STD_TAG_FREE` `UVM_ERROR` without corrupting pool state.
//   * [tag.rob_issue] <std_rob_tracker #(REQ_T, RSP_T)> records issued requests
//     in global age order, rejecting duplicate active tags in unique-ID mode
//     (`STD_TAG_DUP_ISSUE`) or queuing FIFO entries per tag when multi-ID mode
//     is enabled.
//   * [tag.rob_retire] <std_rob_tracker::complete> retires the oldest active
//     request for `tag`, computes completion latency, reports `STD_TAG_PHANTOM`
//     on idle tags, and reports `STD_TAG_ORDER` when `STD_TAG_IN_ORDER` is
//     violated.
//   * [tag.rob_guard] <std_rob_tracker::check_timeouts> reports
//     `STD_TAG_TIMEOUT` once per stalled entry exceeding `max_age_cycles`, and
//     <std_rob_tracker::check_quiescent> reports `STD_TAG_LEAK` if entries
//     remain in flight at EOT.
//
//------------------------------------------------------------------------------

`ifndef STD_TAG_TYPES_SVH
`define STD_TAG_TYPES_SVH

typedef int unsigned     std_tag_id_t;
typedef longint unsigned std_tag_u64_t;

parameter std_tag_id_t STD_TAG_INVALID = 32'hFFFF_FFFF;

// Enum: std_tag_order_e
//
// Global transaction retirement ordering rule enforced by <std_rob_tracker>.
//
//   STD_TAG_OOO      - Out-of-order retirement allowed across distinct tags.
//   STD_TAG_IN_ORDER - Global FIFO retirement order required across all tags.
typedef enum logic {
  STD_TAG_OOO      = 1'b0,
  STD_TAG_IN_ORDER = 1'b1
} std_tag_order_e;

`endif // STD_TAG_TYPES_SVH
