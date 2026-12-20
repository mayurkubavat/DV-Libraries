//------------------------------------------------------------------------------
//
// FILE: toy_duts.sv
//
// std_perf unit testbench — Standalone verification harness for <std_perf>.
//
//------------------------------------------------------------------------------

//------------------------------------------------------------------------------
// Toy RTL designs for std_perf self-tests: synchronous FIFO and N-way arbiter.
//------------------------------------------------------------------------------

//----------------------------------------------------------------------------
// Module: toy_fifo
//
// std_perf unit testbench module `toy_fifo`.
//----------------------------------------------------------------------------
module toy_fifo #(
  parameter int W     = 8,
  parameter int DEPTH = 8,
  parameter int CW    = $clog2(DEPTH + 1)
) (
  input  logic          clk,
  input  logic          rst_n,
  input  logic          push,
  input  logic          pop,
  input  logic [W-1:0]  wdata,
  output logic [W-1:0]  rdata,
  output logic          full,
  output logic          empty,
  output logic [CW-1:0] count
);
  timeunit 1ns;
  timeprecision 1ps;

  logic [W-1:0]             mem[DEPTH];
  logic [$clog2(DEPTH)-1:0] wp;
  logic [$clog2(DEPTH)-1:0] rp;

  assign full  = (count == CW'(DEPTH));
  assign empty = (count == '0);
  assign rdata = mem[rp];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      wp    <= '0;
      rp    <= '0;
      count <= '0;
    end else begin
      if (push && !full) begin
        mem[wp] <= wdata;
        wp      <= wp + 1'b1;
      end
      if (pop && !empty) begin
        rp <= rp + 1'b1;
      end
      count <= count + CW'(push && !full) - CW'(pop && !empty);
    end
  end
endmodule : toy_fifo

//----------------------------------------------------------------------------
// Module: toy_arb
//
// std_perf unit testbench module `toy_arb`.
//----------------------------------------------------------------------------
module toy_arb #(
  parameter int N  = 4,
  parameter bit RR = 1
) (
  input  logic         clk,
  input  logic         rst_n,
  input  logic [N-1:0] req,
  output logic [N-1:0] gnt
);
  timeunit 1ns;
  timeprecision 1ps;

  logic [$clog2(N)-1:0] last;

  always_comb begin
    gnt = '0;
    if (RR) begin
      for (int k = 1; k <= N; k++) begin
        automatic int i = (int'(last) + k) % N;
        if (req[i] && gnt == '0) begin
          gnt[i] = 1'b1;
        end
      end
    end else begin
      for (int i = N - 1; i >= 0; i--) begin
        if (req[i]) begin
          gnt = N'(1) << i;
        end
      end
    end
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      last <= $clog2(N)'(N - 1);
    end else begin
      for (int i = 0; i < N; i++) begin
        if (gnt[i]) begin
          last <= $clog2(N)'(i);
        end
      end
    end
  end
endmodule : toy_arb
