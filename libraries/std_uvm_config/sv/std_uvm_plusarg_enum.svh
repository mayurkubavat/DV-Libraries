//------------------------------------------------------------------------------
//
// CLASS: std_uvm_plusarg_enum #(E)
//
// Parameterized enum command-line plusarg accessor with case-sensitive member
// matching and Levenshtein edit-distance typo suggestions.
//
// CONTRACT
//   * [plusarg.enum] Iterates E.first()..E.next() matching E.name()
//     case-sensitively against +<name>=<member>. On mismatch, reports
//     STD_PLUSARG error with closest enum member suggestion and returns dflt.
//
// Example:
//| burst_e b = std_uvm_plusarg_enum#(burst_e)::get("BURST", INCR, "AXI burst");
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_PLUSARG_ENUM_SVH
`define STD_UVM_PLUSARG_ENUM_SVH

//------------------------------------------------------------------------------
// Class: std_uvm_plusarg_enum
//
// Type-parameterized helper for reading enumeration plusargs of type ~E~.
//------------------------------------------------------------------------------
class std_uvm_plusarg_enum #(type E = int);

  // Function: get
  //
  // Reads ~+<name>=<member>~ and resolves ~<member>~ against enum ~E~ member
  // names case-sensitively. Emits ~STD_PLUSARG~ error with a Levenshtein hint
  // and returns ~dflt~ on mismatch.
  extern static function E get(string name, E dflt, string help = "");

endclass : std_uvm_plusarg_enum

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Reads enum plusarg +<name>=<member> with Levenshtein typo hint on mismatch.
function std_uvm_plusarg_enum::E std_uvm_plusarg_enum::get(
  string name,
  E      dflt,
  string help = ""
);
  string raw;
  string names[$];
  string dflt_s = dflt.name();
  E      cur    = cur.first();

  for (int i = 0; i < cur.num(); i++) begin
    names.push_back(cur.name());
    cur = cur.next();
  end

  if (!std_uvm_plusarg::m_fetch_val_arg(name, "enum", dflt_s, help, raw)) begin
    return dflt;
  end

  cur = cur.first();
  for (int i = 0; i < cur.num(); i++) begin
    if (cur.name() == raw) begin
      std_uvm_plusarg::m_record_spec(name, "enum", dflt_s, cur.name(), 1'b1, help);
      return cur;
    end
    cur = cur.next();
  end

  begin
    string hint  = std_uvm_plusarg::closest_match(raw, names);
    string legal = m_std_pa_join(names, 0, names.size() - 1, ", ");
    std_uvm_plusarg::m_fail_spec(name, "enum", dflt_s, help,
      $sformatf("+%s=%s is not a valid member%s (legal: %s); using default %s",
        name, raw,
        (hint != "") ? $sformatf(" (did you mean %s?)", hint) : "",
        legal, dflt_s));
  end
  return dflt;
endfunction : get

`endif // STD_UVM_PLUSARG_ENUM_SVH
