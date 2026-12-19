`ifndef STD_IRQ_IF_SV
`define STD_IRQ_IF_SV

//------------------------------------------------------------------------------
//
// INTERFACE: std_irq_if
//
// Parameterized synchronous interrupt controller pin interface connecting `N`
// hardware trigger lines (`hw_set`), software Write-1-to-Clear (`sw_w1c_*`)
// and Write-1-to-Set (`sw_w1s_*`) CSR strobes, interrupt mask (`irq_mask`),
// observed raw status (`status`), masked pending (`pending`), and aggregated
// interrupt output (`irq_out`) to <std_irq_monitor #(N)>.
//
// Example:
//| std_irq_if #(.N(32'd16)) u_irq_if (
//|   .clk   (clk),
//|   .rst_n (rst_n)
//| );
//| assign u_irq_if.hw_set      = dut_hw_set;
//| assign u_irq_if.sw_w1c_en   = csr_w1c_en;
//| assign u_irq_if.sw_w1c_data = csr_w1c_data;
//| assign u_irq_if.sw_w1s_en   = csr_w1s_en;
//| assign u_irq_if.sw_w1s_data = csr_w1s_data;
//| assign u_irq_if.irq_mask    = dut_irq_mask;
//| assign u_irq_if.status      = dut_status;
//| assign u_irq_if.pending     = dut_pending;
//| assign u_irq_if.irq_out     = dut_irq_out;
//
// CONTRACT
//   * [if.pins] Exposes `N`-bit `hw_set`, `sw_w1c_data`, `sw_w1s_data`,
//     `irq_mask`, `status`, and `pending`, plus 1-bit `sw_w1c_en`, `sw_w1s_en`,
//     and `irq_out`, sampled synchronously on `@(posedge clk)` with active-low
//     reset `rst_n`.
//   * [if.ff_timing] Inputs `hw_set`, `sw_w1c_en`/`sw_w1c_data`, and
//     `sw_w1s_en`/`sw_w1s_data` sampled on `@(posedge clk)` cycle `t` take
//     effect in registered sticky `status` flip-flops on cycle `t+1`, while
//     raw-level vectors reflect `hw_set` directly on cycle `t`.
//   * [if.isolation] Declares zero nested classes inside the interface so
//     multi-instance parameterization remains isolated across simulators.
//
//------------------------------------------------------------------------------
interface std_irq_if #(
  parameter int unsigned N = 32'd16
) (
  input logic clk,
  input logic rst_n
);
  timeunit 1ns;
  timeprecision 1ps;

  logic [N-1:0] hw_set;
  logic         sw_w1c_en;
  logic [N-1:0] sw_w1c_data;
  logic         sw_w1s_en;
  logic [N-1:0] sw_w1s_data;
  logic [N-1:0] irq_mask;
  logic [N-1:0] status;
  logic [N-1:0] pending;
  logic         irq_out;

endinterface : std_irq_if

`endif // STD_IRQ_IF_SV
