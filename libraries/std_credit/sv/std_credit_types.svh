//------------------------------------------------------------------------------
// File: std_credit_types.svh
// Project: std_credit
// Description: Shared domain state types and pipeline records for std_credit_pkg.
//------------------------------------------------------------------------------
//
// Title: Credit Flow-Control Types
//
// Topic: CONTRACT
//
//   * [credit.state] Every credit pool transitions explicitly across four domain
//     lifecycle states (<std_credit_state_e>): ~STD_CRD_UNINIT~ prior to
//     configuration, ~STD_CRD_ADVERTISING~ while post-reset dynamic credit grants
//     accumulate, ~STD_CRD_ACTIVE~ during normal credit consumption and return,
//     and ~STD_CRD_DRAINING~ when new consumption is closed pending EOT return.
//   * [credit.flight] In-flight consumed credit batches (<std_credit_flight_t>,
//     <std_credit_vc_flight_t>) carry their consumption tick so return latency
//     bounds (~min_ret_latency~) are verified in FIFO order and cleared cleanly
//     on warm reset.
//   * [credit.vc_entry] Virtual-channel entries (<std_credit_vc_entry_t>) track
//     dedicated floor credits separately from borrowed shared overflow credits.
//------------------------------------------------------------------------------

`ifndef STD_CREDIT_TYPES_SVH
`define STD_CREDIT_TYPES_SVH

typedef int unsigned     std_credit_u32_t;
typedef longint unsigned std_credit_u64_t;

// Enum: std_credit_state_e
//
// Lifecycle state of a credit pool or virtual-channel credit pool.
//
//   STD_CRD_UNINIT      - Pool constructed but not yet configured.
//   STD_CRD_ADVERTISING - Post-reset credit advertisement handshake in progress.
//   STD_CRD_ACTIVE      - Active link operation accepting consume and return.
//   STD_CRD_DRAINING    - Drain window accepting returns only prior to EOT check.
typedef enum logic [1:0] {
  STD_CRD_UNINIT      = 2'd0,
  STD_CRD_ADVERTISING = 2'd1,
  STD_CRD_ACTIVE      = 2'd2,
  STD_CRD_DRAINING    = 2'd3
} std_credit_state_e;

// Struct: std_credit_flight_t
//
// Run-length FIFO record for consumed credits awaiting return on a single pool.
typedef struct {
  std_credit_u32_t count;
  std_credit_u64_t consume_tick;
} std_credit_flight_t;

// Struct: std_credit_vc_flight_t
//
// Run-length FIFO record for consumed credits awaiting return on a VC pool.
typedef struct {
  std_credit_u32_t vc;
  std_credit_u32_t count;
  std_credit_u64_t consume_tick;
} std_credit_vc_flight_t;

// Struct: std_credit_vc_entry_t
//
// Per-VC dedicated floor and shared-pool borrowing state plus telemetry counters.
typedef struct {
  std_credit_u32_t ded_max;
  std_credit_u32_t ded_avail;
  std_credit_u32_t ded_in_use;
  std_credit_u32_t shr_borrowed;
  std_credit_u32_t min_avail_seen;
  std_credit_u32_t max_in_use_seen;
  std_credit_u64_t total_consumed;
  std_credit_u64_t total_returned;
  std_credit_u64_t exhausted_events;
  std_credit_u64_t denied_count;
} std_credit_vc_entry_t;

function automatic void _std_credit_push_flight(ref std_credit_flight_t q[$],
                                                input int unsigned n,
                                                input std_credit_u64_t tick);
  std_credit_flight_t rec;
  int q_sz;
  q_sz = q.size();
  if ((q_sz > 0) && (q[q_sz - 1].consume_tick == tick)) begin
    q[q_sz - 1].count += n;
  end else begin
    rec.count = n;
    rec.consume_tick = tick;
    q.push_back(rec);
  end
endfunction : _std_credit_push_flight

function automatic void _std_credit_pop_flight(ref std_credit_flight_t q[$],
                                               input int unsigned n,
                                               input std_credit_u64_t tick,
                                               input int unsigned min_lat,
                                               output bit early_err,
                                               output std_credit_u64_t early_tick);
  int unsigned rem;
  rem = n;
  early_err = 1'b0;
  early_tick = 64'd0;
  while ((rem > 32'd0) && (q.size() > 0)) begin
    int unsigned head_cnt;
    int unsigned take_cnt;
    head_cnt = q[0].count;
    take_cnt = (rem < head_cnt) ? rem : head_cnt;
    if ((!early_err) && (min_lat > 32'd0) &&
        (tick < (q[0].consume_tick + std_credit_u64_t'(min_lat)))) begin
      early_err = 1'b1;
      early_tick = q[0].consume_tick;
    end
    rem -= take_cnt;
    if (take_cnt == head_cnt) begin
      void'(q.pop_front());
    end else begin
      q[0].count = head_cnt - take_cnt;
    end
  end
endfunction : _std_credit_pop_flight

function automatic void _std_credit_push_vc_flight(ref std_credit_vc_flight_t q[$],
                                                   input int unsigned vc,
                                                   input int unsigned n,
                                                   input std_credit_u64_t tick);
  std_credit_vc_flight_t rec;
  int q_sz;
  q_sz = q.size();
  if ((q_sz > 0) && (q[q_sz - 1].vc == vc) && (q[q_sz - 1].consume_tick == tick)) begin
    q[q_sz - 1].count += n;
  end else begin
    rec.vc = vc;
    rec.count = n;
    rec.consume_tick = tick;
    q.push_back(rec);
  end
endfunction : _std_credit_push_vc_flight

function automatic void _std_credit_pop_vc_flight(ref std_credit_vc_flight_t q[$],
                                                  input int unsigned vc,
                                                  input int unsigned n,
                                                  input std_credit_u64_t tick,
                                                  input int unsigned min_lat,
                                                  output bit early_err,
                                                  output std_credit_u64_t early_tick);
  int unsigned rem;
  int idx;
  rem = n;
  idx = 0;
  early_err = 1'b0;
  early_tick = 64'd0;
  while ((rem > 32'd0) && (idx < q.size())) begin
    if (q[idx].vc == vc) begin
      int unsigned take_cnt;
      take_cnt = (rem < q[idx].count) ? rem : q[idx].count;
      if ((!early_err) && (min_lat > 32'd0) &&
          (tick < (q[idx].consume_tick + std_credit_u64_t'(min_lat)))) begin
        early_err = 1'b1;
        early_tick = q[idx].consume_tick;
      end
      rem -= take_cnt;
      if (take_cnt == q[idx].count) begin
        q.delete(idx);
      end else begin
        q[idx].count -= take_cnt;
        idx++;
      end
    end else begin
      idx++;
    end
  end
endfunction : _std_credit_pop_vc_flight

`endif
