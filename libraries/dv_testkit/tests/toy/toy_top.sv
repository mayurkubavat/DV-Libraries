//------------------------------------------------------------------------------
//
// FILE: toy_top.sv
//
// Standalone SystemVerilog twin of ~tests/toy/toy_lib.h~ running on
// <dv_vec_pkg::dv_vec_runner> (`Vtoy_top +VEC=<file.vec> +OUT=<results.txt>`).
//
//------------------------------------------------------------------------------

//------------------------------------------------------------------------------
// Module: toy_top
//
// Top-level test harness driving <toy_lib> through <dv_vec_runner>.
//------------------------------------------------------------------------------
module toy_top;
  timeunit 1ns;
  timeprecision 1ns;

  import dv_vec_pkg::*;

  //----------------------------------------------------------------------------
  // Class: toy_lib
  //
  // Named accumulator model mirroring ~toy_lib.h~ ops, stats, and errors.
  //----------------------------------------------------------------------------
  class toy_lib extends dv_vec_lib;
    longint sum[string];
    longint count[string];
    longint last_t[string];
    string  pending[$];

    // Function: op
    //
    // Executes one vector op (`new`, `add`, `get`, `boom`) on named accumulators.
    virtual function bit op(dv_vec_line l, output real ret, output bit has_ret);
      string o = l.op();
      string n = l.arg(1);
      has_ret = 1'b0;
      ret     = 0.0;
      if (o == "new") begin
        if (sum.exists(n)) begin
          pending.push_back({"object ", n, " exists"});
        end else begin
          sum[n]    = 64'sd0;
          count[n]  = 64'sd0;
          last_t[n] = 64'sd0;
        end
        return 1'b1;
      end
      if (o == "boom") begin
        for (longint i = 64'sd0; i < l.i64(2); i++) begin
          pending.push_back("boom");
        end
        return 1'b1;
      end
      if ((o != "add") && (o != "get")) begin
        return 1'b0;
      end
      if (!sum.exists(n)) begin
        pending.push_back({"no object ", n});
        return 1'b1;
      end
      if (o == "add") begin
        sum[n]   += l.i64(2);
        count[n]++;
        last_t[n] = (l.at >= 64'sd0) ? l.at : now();
      end else begin
        ret     = real'(sum[n]);
        has_ret = 1'b1;
      end
      return 1'b1;
    endfunction : op

    // Function: stat
    //
    // Queries `sum`, `count`, `last_t`, or `mean` for accumulator ~obj~.
    virtual function bit stat(string obj, string st, output real v);
      v = 0.0;
      if (!sum.exists(obj)) begin
        return 1'b0;
      end
      case (st)
        "sum":    v = real'(sum[obj]);
        "count":  v = real'(count[obj]);
        "last_t": v = real'(last_t[obj]);
        "mean": begin
          if (count[obj] != 64'sd0) begin
            v = real'(sum[obj]) / real'(count[obj]);
          end else begin
            return 1'b0;
          end
        end
        default:  return 1'b0;
      endcase
      return 1'b1;
    endfunction : stat

    // Function: kind
    //
    // Returns `"acc"` if ~obj~ exists, otherwise `"-"`.
    virtual function string kind(string obj);
      return sum.exists(obj) ? "acc" : "-";
    endfunction : kind

    // Function: collect_errors
    //
    // Transfers pending error messages into the base `errors` queue.
    virtual function void collect_errors();
      foreach (pending[i]) begin
        errors.push_back(pending[i]);
      end
      pending.delete();
    endfunction : collect_errors
  endclass : toy_lib

  initial begin
    toy_lib       lib;
    dv_vec_runner r;
    string        vec;
    string        out;
    lib = new();
    if (!$value$plusargs("VEC=%s", vec)) begin
      $fatal(1, "+VEC=<file> missing");
    end
    if (!$value$plusargs("OUT=%s", out)) begin
      out = "";
    end
    r = new(lib, vec, out);
    r.run();
    $finish;
  end
endmodule : toy_top
