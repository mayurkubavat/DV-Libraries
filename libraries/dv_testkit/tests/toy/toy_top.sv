//------------------------------------------------------------------------------
//
// FILE: toy_top.sv
//
// dv_testkit unit testbench — Standalone verification harness for <dv_testkit>.
//
//------------------------------------------------------------------------------

// toy_top.sv - the toy library of tests/toy/toy_lib.h, on the SV runner.
//   Vtoy_top +VEC=<file.vec> +OUT=<results.txt>
module toy_top;
  import dv_vec_pkg::*;

  // Accumulators by name; same ops, stats and errors as toy_lib.h.
  class toy_lib extends dv_vec_lib;
    longint sum[string], count[string], last_t[string];
    string  pending[$];

    // Function: op
    //
    // Executes `op`.
    virtual function bit op(dv_vec_line l, output real ret, output bit has_ret);
      string o = l.op(), n = l.arg(1);
      has_ret = 0;
      ret = 0;
      if (o == "new") begin
        if (sum.exists(n)) pending.push_back({"object ", n, " exists"});
        else begin sum[n] = 0; count[n] = 0; last_t[n] = 0; end
        return 1;
      end
      if (o == "boom") begin
        for (longint i = 0; i < l.i64(2); i++) pending.push_back("boom");
        return 1;
      end
      if (o != "add" && o != "get") return 0;
      if (!sum.exists(n)) begin pending.push_back({"no object ", n}); return 1; end
      if (o == "add") begin
        sum[n] += l.i64(2);
        count[n]++;
        last_t[n] = (l.at >= 0) ? l.at : now();
      end else begin
        ret = real'(sum[n]);
        has_ret = 1;
      end
      return 1;
    endfunction

    // Function: stat
    //
    // Executes `stat`.
    virtual function bit stat(string obj, string st, output real v);
      v = 0;
      if (!sum.exists(obj)) return 0;
      case (st)
        "sum":    v = real'(sum[obj]);
        "count":  v = real'(count[obj]);
        "last_t": v = real'(last_t[obj]);
        "mean":   if (count[obj] != 0) v = real'(sum[obj]) / real'(count[obj]); else return 0;
        default:  return 0;
      endcase
      return 1;
    endfunction

    // Function: kind
    //
    // Executes `kind`.
    virtual function string kind(string obj); return sum.exists(obj) ? "acc" : "-"; endfunction

    // Function: collect_errors
    //
    // Executes `collect_errors`.
    virtual function void collect_errors();
      foreach (pending[i]) errors.push_back(pending[i]);
      pending.delete();
    endfunction
  endclass

  initial begin
    toy_lib lib = new();
    dv_vec_runner r;
    string vec, out;
    if (!$value$plusargs("VEC=%s", vec)) $fatal(1, "+VEC=<file> missing");
    if (!$value$plusargs("OUT=%s", out)) out = "";
    r = new(lib, vec, out);
    r.run();
    $finish;
  end
endmodule
