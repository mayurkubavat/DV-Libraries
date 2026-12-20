//------------------------------------------------------------------------------
//
// FILE: std_uvm_probe_types.svh
//
// Hierarchical glob matcher, scope helper, and CONTRACT specification for
// <std_uvm_probe_pkg>.
//
// CONTRACT
//   * [probe.time0] Every bound <std_uvm_probe_if> registers its typed proxy in
//     <std_uvm_probe_registry> during static variable initialization before any
//     `initial` block runs, so <std_uvm_probe::get> and <std_uvm_probe::find>
//     succeed in `build_phase`.
//   * [probe.typed] <std_uvm_probe #(T)> preserves the exact SystemVerilog type
//     ~T~ (including signed enums, negative integrals, and wide packed structs)
//     with zero untyped width-cast sign-extension hazards.
//   * [probe.glob] Hierarchical lookup supports `*` (any run of characters
//     including `.`) and `?` (any single character). <std_uvm_probe::get>
//     reports `STD_UVM_PROBE` error on zero matches, multiple matches, or `$cast`
//     type mismatch.
//   * [probe.sample] On each `@(posedge clk)`: while `rst_n === 1'b0`, the
//     probe increments `reset_count` once per reset assertion and re-arms its
//     baseline; while `rst_n === 1'b1` and enabled, the first post-reset edge
//     captures the baseline without counting a transition, and subsequent edges
//     where `sig !== prev` increment `change_count` and trigger the internal
//     change event in the NBA region (`->>`).
//   * [probe.wait] <std_uvm_probe::wait_change> and <std_uvm_probe::wait_value>
//     sleep on the transition event rather than polling VPI on idle cycles. If
//     `timeout_cycles > 0` expires first, `timed_out()` becomes `1` and a
//     `STD_UVM_PROBE` `UVM_ERROR` is reported.
//   * [probe.ap] When `set_publish_enabled(1'b1)` is set, each post-baseline
//     transition writes a <std_uvm_probe_item #(T)> carrying `path`, `cycle`,
//     `prev_val`, and `cur_val` to `ap`; when disabled (default), zero items
//     are allocated.
//   * [probe.checks] <std_uvm_probe_if> optionally reports `STD_UVM_PROBE_X`
//     once per unknown episode when `CHECK_X == 1'b1` and `STD_UVM_PROBE_STUCK`
//     once per dwell episode when `MAX_STUCK_CYCLES > 0` is exceeded.
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_PROBE_TYPES_SVH
`define STD_UVM_PROBE_TYPES_SVH

//------------------------------------------------------------------------------
// Function: std_uvm_probe_glob
//
// Returns `1` when wildcard pattern ~pat~ (`*` and `?`) matches ~text~.
//------------------------------------------------------------------------------
function automatic bit std_uvm_probe_glob(string pat, string text);
  int pi   = 0;
  int ti   = 0;
  int star = -1;
  int mark = 0;

  while (ti < text.len()) begin
    byte pc;
    byte tc;
    pc = (pi < pat.len()) ? pat.getc(pi) : 8'sd0;
    tc = text.getc(ti);
    if ((pi < pat.len()) && ((pc == 8'sd63) || ((pc != 8'sd42) && (pc == tc)))) begin
      pi++;
      ti++;
    end else if ((pi < pat.len()) && (pc == 8'sd42)) begin
      star = pi;
      pi++;
      mark = ti;
    end else if (star >= 0) begin
      pi = star + 1;
      mark++;
      ti = mark;
    end else begin
      return 1'b0;
    end
  end

  while ((pi < pat.len()) && (pat.getc(pi) == 8'sd42)) begin
    pi++;
  end
  return (pi == pat.len());
endfunction : std_uvm_probe_glob

//------------------------------------------------------------------------------
// Function: std_uvm_probe_scope
//
// Strips the trailing `.m_register` function scope from `$sformatf("%m")` so a
// bound <std_uvm_probe_if> registers under its instance hierarchy path.
//------------------------------------------------------------------------------
function automatic string std_uvm_probe_scope(string raw_scope);
  for (int i = raw_scope.len() - 1; i >= 0; i--) begin
    if (raw_scope.getc(i) == 8'sd46) begin
      return raw_scope.substr(0, i - 1);
    end
  end
  return raw_scope;
endfunction : std_uvm_probe_scope

`endif // STD_UVM_PROBE_TYPES_SVH
