//------------------------------------------------------------------------------
// CLASS: std_perf_time
//
// Shared relational operators, watchdog action types, tolerance-safe ~real~
// comparator, and global simulation tick source for <std_perf_pkg>.
//
// CONTRACT:
//   * When a <std_perf_timebase> module is bound, <now> returns ~cycles~
//     counted on active ~rst_n~ clock edges; otherwise <now> returns ~$time~.
//   * <resolve> maps negative ~at~ values (~-1~) to <now> and passes explicit
//     non-negative timestamps unchanged.
//   * <std_perf_cmp> evaluates ~STD_EQ~ and ~STD_NE~ within ~1e-12~ absolute
//     tolerance rather than exact IEEE-754 ~real~ equality.
//------------------------------------------------------------------------------
`ifndef STD_PERF_TIME_SVH
`define STD_PERF_TIME_SVH

typedef enum int {
  STD_LE = 0,
  STD_LT = 1,
  STD_GE = 2,
  STD_GT = 3,
  STD_EQ = 4,
  STD_NE = 5
} std_perf_op_e;

typedef enum int {
  STD_PERF_ACT_ERROR = 0,
  STD_PERF_ACT_WARN  = 1,
  STD_PERF_ACT_INFO  = 2,
  STD_PERF_ACT_FATAL = 3,
  STD_PERF_ACT_NONE  = 4
} std_perf_action_e;

//------------------------------------------------------------------------------
// Function: std_perf_cmp
//
// Return ~1~ when ~v~ satisfies ~op~ against ~limit~. Uses a ~1e-12~ epsilon
// band for ~STD_EQ~ and ~STD_NE~ to avoid exact ~real~ equality hazards.
//------------------------------------------------------------------------------
function automatic bit std_perf_cmp(real v, std_perf_op_e op, real limit);
  real diff = (v > limit) ? (v - limit) : (limit - v);
  case (op)
    STD_LE:  return (v <= limit);
    STD_LT:  return (v < limit);
    STD_GE:  return (v >= limit);
    STD_GT:  return (v > limit);
    STD_EQ:  return (diff <= 1.0e-12);
    STD_NE:  return (diff > 1.0e-12);
    default: return 1'b0;
  endcase
endfunction : std_perf_cmp

//------------------------------------------------------------------------------
// Function: std_perf_op_str
//
// Return the printable operator symbol (~"<="~ .. ~"!="~) for ~op~.
//------------------------------------------------------------------------------
function automatic string std_perf_op_str(std_perf_op_e op);
  case (op)
    STD_LE:  return "<=";
    STD_LT:  return "<";
    STD_GE:  return ">=";
    STD_GT:  return ">";
    STD_EQ:  return "==";
    STD_NE:  return "!=";
    default: return "?";
  endcase
endfunction : std_perf_op_str

// Global simulation tick timebase class.
class std_perf_time;

  static longint cycles     = 0;
  static bit     have_clock = 1'b0;

  //----------------------------------------------------------------------------
  // Function: now
  //
  // Return current tick count (~cycles~ when <std_perf_timebase> is active,
  // else ~$time~).
  //----------------------------------------------------------------------------
  static function longint now();
    return have_clock ? cycles : longint'($time);
  endfunction : now

  //----------------------------------------------------------------------------
  // Function: resolve
  //
  // Resolve timestamp ~at~ (<now> when ~at < 0~, else ~at~).
  //----------------------------------------------------------------------------
  static function longint resolve(longint at);
    return (at < 0) ? now() : at;
  endfunction : resolve

endclass : std_perf_time

`endif // STD_PERF_TIME_SVH
