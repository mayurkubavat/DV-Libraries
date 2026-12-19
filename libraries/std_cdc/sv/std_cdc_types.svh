//------------------------------------------------------------------------------
//
// FILE: std_cdc_types.svh
//
// Clock-domain crossing (CDC) synchronizer and Multi-Cycle Path (MCP) mode
// enumerations, handshake lifecycle states, and normative CONTRACT
// specification for <std_cdc_pkg>.
//
// CONTRACT
//   * [cdc.modes] <std_cdc_sync_mode_e> selects single-bit level/pulse checking
//     (`STD_CDC_SINGLE_BIT`) or multi-bit Gray-coded bus checking
//     (`STD_CDC_GRAY_BUS`); <std_cdc_mcp_mode_e> selects return-to-zero
//     4-phase handshaking (`STD_CDC_FOUR_PHASE`) or non-return-to-zero toggle
//     2-phase handshaking (`STD_CDC_TWO_PHASE`).
//   * [cdc.item] <std_cdc_item #(W)> carries `data`, `launch_time_ns`,
//     `capture_time_ns`, and `src_hold_cycles`, implementing `do_copy`,
//     `do_compare`, and `convert2string` without `uvm_field_*` macros.
//   * [cdc.sync_mon] <std_cdc_sync_monitor #(W, STAGES)> passively monitors
//     <std_cdc_sync_if #(W, STAGES)> across asynchronous `src_clk` and
//     `dst_clk`, reporting `STD_CDC_GRAY_VIOLATION` on multi-bit transitions in
//     `STD_CDC_GRAY_BUS` mode, `STD_CDC_GLITCH_PULSE` when `src_sig` changes
//     before holding stable for `min_src_hold_cycles` `src_clk` edges or
//     `min_dst_edges` `dst_clk` edges, and `STD_CDC_SRC_X` on unknown `src_sig`
//     values out of reset.
//   * [cdc.mcp_mon] <std_cdc_mcp_monitor #(W)> passively monitors
//     <std_cdc_mcp_if #(W)> across `src_clk` and `dst_clk`, reporting
//     `STD_CDC_MCP_DATA_UNSTABLE` if `src_data` mutates while a transfer is in
//     flight, `STD_CDC_MCP_REQ_PROTO` on illegal 4-phase or 2-phase `src_req`
//     transitions, and `STD_CDC_MCP_DATA_MISMATCH` if destination capture on
//     `dst_load` fails to latch `launched_data` into `dst_data`.
//   * [cdc.report] Both monitors publish verified items on `ap` and emit
//     crossing telemetry summaries under `"STD_CDC"` in `report_phase`.
//
//------------------------------------------------------------------------------

`ifndef STD_CDC_TYPES_SVH
`define STD_CDC_TYPES_SVH

localparam string STD_CDC_VIF_KEY = "vif";

// Enum: std_cdc_sync_mode_e
//
// Synchronizer source-transition protocol mode for <std_cdc_sync_monitor>.
//
//   STD_CDC_SINGLE_BIT - Single-bit level or pulse synchronizer mode.
//   STD_CDC_GRAY_BUS   - Multi-bit Gray-coded bus mode (`<= 1` bit change per `src_clk` edge).
typedef enum logic {
  STD_CDC_SINGLE_BIT = 1'b0,
  STD_CDC_GRAY_BUS   = 1'b1
} std_cdc_sync_mode_e;

// Enum: std_cdc_mcp_mode_e
//
// Multi-Cycle Path (MCP) request/acknowledge handshake protocol mode for
// <std_cdc_mcp_monitor>.
//
//   STD_CDC_FOUR_PHASE - Level handshake (`req` 0->1, `ack` 0->1, `req` 1->0, `ack` 1->0).
//   STD_CDC_TWO_PHASE  - Toggle handshake (`req` flips once per transfer until `ack == req`).
typedef enum logic {
  STD_CDC_FOUR_PHASE = 1'b0,
  STD_CDC_TWO_PHASE  = 1'b1
} std_cdc_mcp_mode_e;

// Enum: std_cdc_mcp_phase_e
//
// Source-domain MCP handshake lifecycle state tracked by <std_cdc_mcp_monitor>.
typedef enum logic [1:0] {
  STD_CDC_MCP_IDLE        = 2'd0,
  STD_CDC_MCP_WAIT_ACK_HI = 2'd1,
  STD_CDC_MCP_WAIT_REQ_LO = 2'd2,
  STD_CDC_MCP_WAIT_ACK_LO = 2'd3
} std_cdc_mcp_phase_e;

`endif // STD_CDC_TYPES_SVH
