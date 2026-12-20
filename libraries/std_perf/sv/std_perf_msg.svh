//------------------------------------------------------------------------------
// CLASS: std_perf_msg
//
// Diagnostic router for <std_perf_pkg>. Counts errors and warnings, routes to
// UVM reporting when ~STD_PERF_UVM~ is defined, and supports in-memory error
// interception via <catch_errors> for negative contract testing.
//
// CONTRACT:
//   * Every API misuse and failed SLA check calls <error> and increments
//     ~n_errors~.
//   * When ~catching~ is enabled via <catch_errors>, errors are appended to
//     ~caught~ instead of invoking ~$error~ / ~uvm_report_error~.
//   * <warn> and <info> never halt simulation; ~quiet~ suppresses <info>.
//------------------------------------------------------------------------------
`ifndef STD_PERF_MSG_SVH
`define STD_PERF_MSG_SVH

// Diagnostic router class for std_perf_pkg.
class std_perf_msg;

  static int    n_errors   = 0;
  static int    n_warnings = 0;
  static bit    catching   = 1'b0;
  static string caught[$]  = '{};
  static bit    quiet      = 1'b0;

  //----------------------------------------------------------------------------
  // Function: catch_errors
  //
  // Enable or disable in-memory capture of <error> messages into ~caught~.
  //----------------------------------------------------------------------------
  extern static function void catch_errors(bit on);

  //----------------------------------------------------------------------------
  // Function: was_caught
  //
  // Return ~1~ and remove the first entry in ~caught~ containing ~part~, or ~0~
  // if no matching error was captured.
  //----------------------------------------------------------------------------
  extern static function bit was_caught(string part);

  //----------------------------------------------------------------------------
  // Function: error
  //
  // Report an error with tag ~id~ and text ~msg~, incrementing ~n_errors~.
  //----------------------------------------------------------------------------
  extern static function void error(string id, string msg);

  //----------------------------------------------------------------------------
  // Function: warn
  //
  // Report a warning with tag ~id~ and text ~msg~, incrementing ~n_warnings~.
  //----------------------------------------------------------------------------
  extern static function void warn(string id, string msg);

  //----------------------------------------------------------------------------
  // Function: info
  //
  // Report an informational message unless ~quiet~ is set.
  //----------------------------------------------------------------------------
  extern static function void info(string id, string msg);

  //----------------------------------------------------------------------------
  // Function: contains
  //
  // Return ~1~ if ~part~ is a substring of ~s~ (empty ~part~ matches all).
  //----------------------------------------------------------------------------
  extern static function bit contains(string s, string part);

endclass : std_perf_msg

// Implementation of std_perf_msg::catch_errors.
function void std_perf_msg::catch_errors(bit on);
  catching = on;
  if (on) begin
    caught.delete();
  end
endfunction : catch_errors

// Implementation of std_perf_msg::was_caught.
function bit std_perf_msg::was_caught(string part);
  foreach (caught[i]) begin
    if (std_perf_msg::contains(caught[i], part)) begin
      caught.delete(i);
      return 1'b1;
    end
  end
  return 1'b0;
endfunction : was_caught

// Implementation of std_perf_msg::error.
function void std_perf_msg::error(string id, string msg);
  n_errors++;
  if (catching) begin
    caught.push_back({"[", id, "] ", msg});
    return;
  end
`ifdef STD_PERF_UVM
  uvm_pkg::uvm_report_error(id, msg, uvm_pkg::UVM_NONE);
`else
  $error("[%s] %s", id, msg);
`endif
endfunction : error

// Implementation of std_perf_msg::warn.
function void std_perf_msg::warn(string id, string msg);
  n_warnings++;
`ifdef STD_PERF_UVM
  uvm_pkg::uvm_report_warning(id, msg, uvm_pkg::UVM_NONE);
`else
  $warning("[%s] %s", id, msg);
`endif
endfunction : warn

// Implementation of std_perf_msg::info.
function void std_perf_msg::info(string id, string msg);
  if (quiet) begin
    return;
  end
`ifdef STD_PERF_UVM
  uvm_pkg::uvm_report_info(id, msg, uvm_pkg::UVM_LOW);
`else
  $display("[%s] %s", id, msg);
`endif
endfunction : info

// Implementation of std_perf_msg::contains.
function bit std_perf_msg::contains(string s, string part);
  if (part.len() == 0) begin
    return 1'b1;
  end
  for (int i = 0; i + part.len() <= s.len(); i++) begin
    if (s.substr(i, i + part.len() - 1) == part) begin
      return 1'b1;
    end
  end
  return 1'b0;
endfunction : contains

`endif // STD_PERF_MSG_SVH
