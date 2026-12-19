`ifndef STD_CDC_SYNC_IF_SV
`define STD_CDC_SYNC_IF_SV

//------------------------------------------------------------------------------
//
// INTERFACE: std_cdc_sync_if
//
// Parameterized dual-clock synchronizer interface connecting `W`-bit source
// signal `src_sig` (`src_clk`, `src_rst_n`) and synchronized destination signal
// `dst_sig` (`dst_clk`, `dst_rst_n`) to <std_cdc_sync_monitor #(W, STAGES)>.
// Includes an optional LFSR-driven behavioral metastability jitter model
// (`sync_model_out`) that independently injects `STAGES` or `STAGES + 1`
// `dst_clk` cycles of delay per bit when `jitter_en` is `1'b1`.
//
// Example:
//| std_cdc_sync_if #(.W(32'd4), .STAGES(32'd2)) u_sync_if (
//|   .src_clk   (src_clk),
//|   .src_rst_n (src_rst_n),
//|   .dst_clk   (dst_clk),
//|   .dst_rst_n (dst_rst_n)
//| );
//| assign u_sync_if.src_sig = gray_ptr_q;
//| assign u_sync_if.dst_sig = u_sync_if.sync_model_out;
//
// CONTRACT
//   * [sync_if.pins] Exposes `W`-bit `src_sig` launched in `src_clk` (active-low
//     `src_rst_n`) and `W`-bit `dst_sig` observed in `dst_clk` (active-low
//     `dst_rst_n`).
//   * [sync_if.jitter] Implements a `STAGES`-stage synchronizer producing
//     `sync_model_out` on `@(posedge dst_clk or negedge dst_rst_n)`: when
//     `jitter_en` is `1'b0`, every bit experiences `STAGES` `dst_clk` cycles of
//     latency; when `jitter_en` is `1'b1`, each transitioning bit `b`
//     independently experiences `STAGES` or `STAGES + 1` `dst_clk` cycles of
//     latency selected by 32-bit Galois `lfsr` state (`meta_hold_q[b]` pulses
//     high on each injected extra-cycle hold).
//   * [sync_if.isolation] Declares zero nested classes inside the interface so
//     multi-instance parameterization remains isolated across simulators.
//
//------------------------------------------------------------------------------
interface std_cdc_sync_if #(
  parameter int unsigned W      = 32'd4,
  parameter int unsigned STAGES = 32'd2
) (
  input logic src_clk,
  input logic src_rst_n,
  input logic dst_clk,
  input logic dst_rst_n
);
  timeunit 1ns;
  timeprecision 1ps;

  localparam int unsigned TOP_STAGE = (STAGES > 32'd1) ? (STAGES - 32'd1) : 32'd0;

  logic [W-1:0] src_sig;
  logic [W-1:0] dst_sig;

  bit           jitter_en = 1'b0;
  logic [31:0]  lfsr;
  logic [W-1:0] meta_hold_q;
  logic [W-1:0] sync_pipe[0:TOP_STAGE];
  logic [W-1:0] sync_model_out;

  assign sync_model_out = sync_pipe[TOP_STAGE];

  always_ff @(posedge dst_clk or negedge dst_rst_n) begin
    if (!dst_rst_n) begin
      lfsr        <= 32'hACE1_CAFE;
      meta_hold_q <= '0;
      for (int unsigned s = 32'd0; s <= TOP_STAGE; s++) begin
        sync_pipe[s] <= '0;
      end
    end else begin
      if ((lfsr == 32'd0) || $isunknown(lfsr)) begin
        lfsr <= 32'hACE1_CAFE;
      end else begin
        lfsr <= {lfsr[30:0], 1'b0} ^ (lfsr[31] ? 32'h8020_0003 : 32'h0000_0000);
      end

      for (int unsigned b = 32'd0; b < W; b++) begin
        if (meta_hold_q[b]) begin
          sync_pipe[0][b] <= src_sig[b];
          meta_hold_q[b]  <= 1'b0;
        end else if (jitter_en && (src_sig[b] !== sync_pipe[0][b]) &&
                     (lfsr[b & 32'd31] === 1'b1)) begin
          sync_pipe[0][b] <= sync_pipe[0][b];
          meta_hold_q[b]  <= 1'b1;
        end else begin
          sync_pipe[0][b] <= src_sig[b];
          meta_hold_q[b]  <= 1'b0;
        end
      end

      for (int unsigned s = 32'd1; s <= TOP_STAGE; s++) begin
        sync_pipe[s] <= sync_pipe[s - 32'd1];
      end
    end
  end

endinterface : std_cdc_sync_if

`endif // STD_CDC_SYNC_IF_SV
