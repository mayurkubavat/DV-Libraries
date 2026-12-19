//------------------------------------------------------------------------------
//
// FILE: std_mem_types.svh
//
// SRAM port-topology enumerations, unwritten-byte initialization policies,
// cross-port read/write hazard policies, telemetry records, and CONTRACT
// specification for <std_mem_pkg>.
//
// CONTRACT
//   * [mem.types] <std_sram_type_e> defines `STD_SRAM_1RW`, `STD_SRAM_1R1W`,
//     and `STD_SRAM_2RW`; <std_mem_init_e> defines `STD_MEM_INIT_UNINIT`,
//     `STD_MEM_INIT_ZERO`, and `STD_MEM_INIT_SEED`; <std_sram_hazard_e> defines
//     `STD_SRAM_HAZARD_ERROR`, `STD_SRAM_READ_FIRST`, and
//     `STD_SRAM_WRITE_FIRST`.
//   * [mem.item] <std_mem_item #(ADDR_W, DATA_W, STRB_W)> records `is_write`,
//     `port_b`, `addr`, `data`, `strb`, `is_poison`, and `cycle`, implementing
//     `do_copy`, `do_compare`, and `convert2string` with zero `uvm_field_*`
//     macros.
//   * [mem.model] <std_mem_model #(DATA_W, STRB_W)> stores sparse 64-bit
//     word-addressed data, per-byte validity masks, and per-word poison flags,
//     synthesizing unwritten bytes according to <std_mem_init_e> and supporting
//     hex backdoor preload/dump via `load_memh` and `dump_memh`.
//   * [mem.safety] <std_sram_monitor #(ADDR_W, DATA_W, STRB_W)> checks unknown
//     controls (`STD_SRAM_CTRL_X`), port-role violations (`STD_SRAM_PORT_ROLE`),
//     overlapping same-address dual writes (`STD_SRAM_WW_COLLISION`), cross-port
//     read/write hazards (`STD_SRAM_RW_HAZARD`), uninitialized reads
//     (`STD_SRAM_UNINIT_RD`), and pipelined read data equality
//     (`STD_SRAM_DATA_MISMATCH`).
//   * [mem.report] <std_sram_monitor #(ADDR_W, DATA_W, STRB_W)> broadcasts
//     observed SRAM transactions on `ap` and logs a summary under `STD_MEM` in
//     `report_phase`.
//
//------------------------------------------------------------------------------

`ifndef STD_MEM_TYPES_SVH
`define STD_MEM_TYPES_SVH

typedef int unsigned     std_mem_u32_t;
typedef longint unsigned std_mem_addr_t;

// Enum: std_sram_type_e
//
// Synchronous SRAM port topology selector for <std_sram_monitor>.
//
//   STD_SRAM_1RW  - Single read/write Port A; Port B must stay idle (`b_en=0`).
//   STD_SRAM_1R1W - Dedicated write Port A (`a_we=1`) and read Port B (`b_we=0`).
//   STD_SRAM_2RW  - True dual read/write Ports A and B.
typedef enum logic [1:0] {
  STD_SRAM_1RW  = 2'd0,
  STD_SRAM_1R1W = 2'd1,
  STD_SRAM_2RW  = 2'd2
} std_sram_type_e;

// Enum: std_mem_init_e
//
// Unwritten byte-lane initialization policy for <std_mem_model>.
//
//   STD_MEM_INIT_UNINIT - Tracks byte-lane validity; unwritten lanes report `0`
//                         in `valid_mask` so monitors can flag uninit reads.
//   STD_MEM_INIT_ZERO   - Synthesizes `8'h00` for unwritten byte lanes.
//   STD_MEM_INIT_SEED   - Synthesizes deterministic splitmix64 hash bytes of
//                         `(seed ^ word_addr)` for unwritten byte lanes.
typedef enum logic [1:0] {
  STD_MEM_INIT_UNINIT = 2'd0,
  STD_MEM_INIT_ZERO   = 2'd1,
  STD_MEM_INIT_SEED   = 2'd2
} std_mem_init_e;

// Enum: std_sram_hazard_e
//
// Same-cycle same-address cross-port read/write hazard policy for
// <std_sram_monitor>.
//
//   STD_SRAM_HAZARD_ERROR - Treats simultaneous R+W to one address as illegal.
//   STD_SRAM_READ_FIRST   - Expects read port to return pre-write old data.
//   STD_SRAM_WRITE_FIRST  - Expects read port to return byte-merged write data.
typedef enum logic [1:0] {
  STD_SRAM_HAZARD_ERROR = 2'd0,
  STD_SRAM_READ_FIRST   = 2'd1,
  STD_SRAM_WRITE_FIRST  = 2'd2
} std_sram_hazard_e;

// Struct: std_sram_stat_t
//
// Cumulative SRAM transaction, hazard, uninitialized-read, and poison-read
// telemetry maintained by <std_sram_monitor>.
typedef struct {
  longint unsigned writes;
  longint unsigned reads;
  longint unsigned hazards_seen;
  longint unsigned uninit_reads;
  longint unsigned poison_reads;
} std_sram_stat_t;

`endif // STD_MEM_TYPES_SVH
