//------------------------------------------------------------------------------
//
// FILE: std_uvm_plusarg_types.svh
//
// Shared registry record types and CONTRACT specification for
// <std_uvm_plusarg_pkg>.
//
// CONTRACT
//   * [plusarg.u32] get_u32(name, dflt, min_val, max_val, help) parses an
//     unsigned 32-bit integer (decimal, 0x/'h hex, 0b/'b binary, 0o/'o octal,
//     with optional '_' separators) within [min_val:max_val]. Invalid syntax
//     or out-of-range input reports STD_PLUSARG error and returns dflt.
//   * [plusarg.i64] get_i64(name, dflt, min_val, max_val, help) parses a
//     signed 64-bit integer within [min_val:max_val]. Invalid input reports
//     STD_PLUSARG error and returns dflt.
//   * [plusarg.u64] get_u64(name, dflt, help) parses an unsigned 64-bit
//     integer (decimal, 0x/'h hex, 0b/'b binary, 0o/'o octal, '_' separators).
//     Invalid or negative input reports STD_PLUSARG error and returns dflt.
//   * [plusarg.bool] get_bool(name, dflt, help) accepts bare +NAME as 1 and
//     +NAME=1/0/true/false/yes/no/on/off (case-insensitive). Invalid text
//     reports STD_PLUSARG error and returns dflt.
//   * [plusarg.str] get_string(name, dflt, help) returns the text after '='
//     for +NAME=<val>, or dflt if absent. Bare +NAME without '=' is an error.
//   * [plusarg.real] get_real(name, dflt, help) parses a floating-point number
//     and reports STD_PLUSARG error on malformed text.
//   * [plusarg.time] get_time(name, dflt, help) and get_time_ps(name, dflt_ps,
//     help) parse time literals with ps, ns, us, ms, or s units safely into
//     the 1ns package timescale and exact picoseconds respectively.
//   * [plusarg.list] get_list(name, out, sep) splits +NAME=a,b,c on sep into
//     trimmed non-empty elements in out[$].
//   * [plusarg.enum] std_uvm_plusarg_enum#(E)::get(name, dflt, help) matches
//     E.name() case-sensitively and suggests the closest enum member via
//     Levenshtein edit distance on mismatch with STD_PLUSARG error.
//   * [plusarg.unused] check_unused(as_error) scans all command-line plusargs,
//     ignores built-in/allowed prefixes and explicitly allowed args, and
//     reports unqueried plusargs with a Levenshtein hint against m_specs.
//   * [plusarg.report] report(verb) prints a formatted UVM table of all
//     queried plusargs, effective values, defaults, and sources.
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_PLUSARG_TYPES_SVH
`define STD_UVM_PLUSARG_TYPES_SVH

//------------------------------------------------------------------------------
// Struct: std_uvm_plusarg_entry_t
//
// Registry entry describing one queried command-line plusarg.
//------------------------------------------------------------------------------
typedef struct {
  string name;
  string kind;
  string dflt_str;
  string actual_str;
  bit    from_cli;
  string help;
} std_uvm_plusarg_entry_t;

// uvmcheck:waive-next-line SV-NAM-111,SV-STY-004 -- spec-mandated _s alias
typedef std_uvm_plusarg_entry_t std_uvm_plusarg_entry_s;
typedef byte unsigned       m_std_pa_byte_t;
typedef longint unsigned    m_std_pa_u64_t;

`endif // STD_UVM_PLUSARG_TYPES_SVH
