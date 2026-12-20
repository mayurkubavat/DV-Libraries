//------------------------------------------------------------------------------
//
// CLASS: std_uvm_plusarg
//
// Static typed command-line plusarg reader, registry, spell-checker, and
// summary reporter built on <uvm_cmdline_processor>.
//
// CONTRACT
//   * [plusarg.registry] Records every queried plusarg in m_specs[string] with
//     kind, default, effective value, CLI presence, and help text.
//   * [plusarg.typed] Typed getters parse u32, i64, u64, bool, string, real,
//     time (1ns package scale and exact ps), and delimited lists without
//     custom meta-switches.
//   * [plusarg.unused] check_unused scans uvm_cmdline_processor::get_plusargs,
//     honors allow_prefix and allow_arg, and reports unqueried switches as
//     STD_PLUSARG errors with Levenshtein edit-distance hints.
//
// Example:
//| int unsigned n = std_uvm_plusarg::get_u32("NUM_TXN", 100, 1, 10000, "txn count");
//| bit fast       = std_uvm_plusarg::get_bool("FAST", 0, "fast mode");
//| time win       = std_uvm_plusarg::get_time("HB_WIN", 200ns, "heartbeat window");
//| void'(std_uvm_plusarg::check_unused(1));
//| std_uvm_plusarg::report(UVM_LOW);
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_PLUSARG_SVH
`define STD_UVM_PLUSARG_SVH

// Package-internal byte accessor avoiding signedness and associative warnings.
function automatic byte unsigned m_std_pa_char(string s, int idx);
  return m_std_pa_byte_t'(s.getc(idx));
endfunction : m_std_pa_char

// Package-internal ASCII whitespace predicate.
function automatic bit m_std_pa_is_space(byte unsigned ch);
  return (ch == 8'h20) || (ch == 8'h09) || (ch == 8'h0d) || (ch == 8'h0a);
endfunction : m_std_pa_is_space

// Package-internal ASCII trimmer.
function automatic string m_std_pa_trim(string s);
  int lo = 0;
  int hi = s.len() - 1;
  while ((lo <= hi) && m_std_pa_is_space(m_std_pa_char(s, lo))) begin
    lo++;
  end
  while ((hi >= lo) && m_std_pa_is_space(m_std_pa_char(s, hi))) begin
    hi--;
  end
  return (lo > hi) ? "" : s.substr(lo, hi);
endfunction : m_std_pa_trim

// Package-internal balanced recursive string joiner avoiding O(N^2) loop concat.
function automatic string m_std_pa_join(
  const ref string items[$],
  input int        lo,
  input int        hi,
  input string     sep
);
  int mid;
  if (lo > hi) begin
    return "";
  end
  if (lo == hi) begin
    return items[lo];
  end
  mid = lo + ((hi - lo) / 32'sd2);
  return {m_std_pa_join(items, lo, mid, sep), sep, m_std_pa_join(items, mid + 1, hi, sep)};
endfunction : m_std_pa_join

// Package-internal optional '+'/'-' sign consumer.
function automatic void m_std_pa_skip_sign(string t, inout int idx);
  if (idx < t.len()) begin
    byte unsigned ch = m_std_pa_char(t, idx);
    if ((ch == 8'h2b) || (ch == 8'h2d)) begin
      idx++;
    end
  end
endfunction : m_std_pa_skip_sign

// Package-internal decimal digit run consumer.
function automatic int m_std_pa_scan_dec(string t, inout int idx);
  int count = 0;
  while (idx < t.len()) begin
    byte unsigned ch = m_std_pa_char(t, idx);
    if ((ch >= 8'h30) && (ch <= 8'h39)) begin
      idx++;
      count++;
    end else begin
      break;
    end
  end
  return count;
endfunction : m_std_pa_scan_dec

// Package-internal radix prefix consumer for 0x/'h, 0b/'b, 0o/'o, and 'd.
function automatic void m_std_pa_detect_radix(
  string     t,
  inout int  idx,
  output int base
);
  base = 32'sd10;
  if ((idx + 1) < t.len()) begin
    byte unsigned c0 = m_std_pa_char(t, idx);
    byte unsigned c1 = m_std_pa_char(t, idx + 1);
    if ((c0 == 8'h30) || (c0 == 8'h27)) begin
      case (c1)
        8'h78, 8'h68: begin
          base = 32'sd16;
          idx += 32'sd2;
        end
        8'h62: begin
          base = 32'sd2;
          idx += 32'sd2;
        end
        8'h6f: begin
          base = 32'sd8;
          idx += 32'sd2;
        end
        8'h64: begin
          base = 32'sd10;
          idx += 32'sd2;
        end
        default: begin
        end
      endcase
    end
  end
endfunction : m_std_pa_detect_radix

// Package-internal lowercase hex digit decoder.
function automatic int m_std_pa_digit_val(byte unsigned ch);
  if ((ch >= 8'h30) && (ch <= 8'h39)) begin
    return int'(ch - 8'h30);
  end
  if ((ch >= 8'h61) && (ch <= 8'h66)) begin
    return int'(ch - 8'h61) + 32'sd10;
  end
  return -1;
endfunction : m_std_pa_digit_val

// Package-internal 128-bit signed/unsigned integer parser.
function automatic bit m_std_pa_parse_int128(
  string               text,
  output bit           neg,
  output logic [127:0] mag,
  output string        why
);
  string t    = m_std_pa_trim(text).tolower();
  int    base = 32'sd10;
  int    idx  = 0;
  int    ndig = 0;

  neg = 1'b0;
  mag = 128'd0;
  why = "";
  if (t == "") begin
    why = "empty numeric value";
    return 1'b0;
  end
  if (m_std_pa_char(t, 0) == 8'h2d) begin
    neg = 1'b1;
    idx = 1;
  end else if (m_std_pa_char(t, 0) == 8'h2b) begin
    idx = 1;
  end

  m_std_pa_detect_radix(t, idx, base);
  for (; idx < t.len(); idx++) begin
    byte unsigned ch = m_std_pa_char(t, idx);
    int           dig;
    logic [159:0] wide;
    if (ch == 8'h5f) begin
      continue;
    end
    dig = m_std_pa_digit_val(ch);
    if ((dig < 0) || (dig >= base)) begin
      why = $sformatf("'%s' is not a valid base-%0d integer", text, base);
      return 1'b0;
    end
    wide = ({32'd0, mag} * base) + dig;
    if ((wide >> 32'd128) != 160'd0) begin
      why = $sformatf("'%s' overflows 128-bit integer parser", text);
      return 1'b0;
    end
    mag = wide[32'd127:0];
    ndig++;
  end
  if (ndig == 0) begin
    why = $sformatf("'%s' contains no digits", text);
    return 1'b0;
  end
  return 1'b1;
endfunction : m_std_pa_parse_int128

// Package-internal floating-point literal parser.
function automatic bit m_std_pa_parse_real(
  string        text,
  output real   val,
  output string why
);
  string t    = m_std_pa_trim(text);
  int    idx  = 0;
  int    ndig = 0;

  val = 0.0;
  why = "";
  m_std_pa_skip_sign(t, idx);
  ndig += m_std_pa_scan_dec(t, idx);
  if ((idx < t.len()) && (m_std_pa_char(t, idx) == 8'h2e)) begin
    idx++;
    ndig += m_std_pa_scan_dec(t, idx);
  end
  if ((ndig > 0) && (idx < t.len()) &&
      ((m_std_pa_char(t, idx) == 8'h65) || (m_std_pa_char(t, idx) == 8'h45))) begin
    idx++;
    m_std_pa_skip_sign(t, idx);
    if (m_std_pa_scan_dec(t, idx) == 0) begin
      ndig = 0;
    end
  end
  if ((ndig == 0) || (idx != t.len())) begin
    why = $sformatf("'%s' is not a valid real number", text);
    return 1'b0;
  end
  val = t.atoreal();
  return 1'b1;
endfunction : m_std_pa_parse_real

// Package-internal time suffix resolver into picosecond scale factor.
function automatic bit m_std_pa_unit_ps(
  string                  unit_part,
  output longint unsigned scale_ps
);
  scale_ps = 64'd0;
  if (unit_part == "s") begin
    scale_ps = 64'd1_000_000_000_000;
    return 1'b1;
  end
  if ((unit_part.len() == 32'sd2) && (m_std_pa_char(unit_part, 1) == 8'h73)) begin
    case (m_std_pa_char(unit_part, 0))
      8'h70: scale_ps = 64'd1;
      8'h6e: scale_ps = 64'd1_000;
      8'h75: scale_ps = 64'd1_000_000;
      8'h6d: scale_ps = 64'd1_000_000_000;
      default: return 1'b0;
    endcase
    return 1'b1;
  end
  return 1'b0;
endfunction : m_std_pa_unit_ps

// Package-internal helper splitting lowercase time token into stripped number and unit.
function automatic void m_std_pa_split_time_token(
  string        t,
  output string num_part,
  output string unit_part
);
  int    u_start;
  string parts[$];

  u_start = t.len();
  while ((u_start > 0) &&
         (m_std_pa_char(t, u_start - 1) >= 8'h61) &&
         (m_std_pa_char(t, u_start - 1) <= 8'h7a)) begin
    u_start--;
  end
  num_part  = (u_start > 0) ? m_std_pa_trim(t.substr(0, u_start - 1)) : "";
  unit_part = (u_start < t.len()) ? t.substr(u_start, t.len() - 1) : "";
  for (int i = 0; i < num_part.len(); i++) begin
    if (m_std_pa_char(num_part, i) != 8'h5f) begin
      parts.push_back(num_part.substr(i, i));
    end
  end
  num_part = m_std_pa_join(parts, 0, parts.size() - 1, "");
endfunction : m_std_pa_split_time_token

// Package-internal time string parser returning exact picoseconds.
function automatic bit m_std_pa_parse_time_ps(
  string                  text,
  output longint unsigned out_ps,
  output string           why
);
  string           t;
  string           num_part;
  string           unit_part;
  longint unsigned scale_ps;
  real             num_real;
  bit              neg_i;
  logic [127:0]    mag_i;
  string           why_i;

  t      = m_std_pa_trim(text).tolower();
  out_ps = 64'd0;
  why    = "";
  if ((t == "") || (t == "0")) begin
    why = (t == "") ? "empty time value" : "";
    return (t == "0");
  end

  m_std_pa_split_time_token(t, num_part, unit_part);
  if (!m_std_pa_unit_ps(unit_part, scale_ps)) begin
    why = $sformatf("'%s' must end with ps, ns, us, ms, or s", text);
    return 1'b0;
  end
  if (m_std_pa_parse_int128(num_part, neg_i, mag_i, why_i)) begin
    if (neg_i && (mag_i != 128'd0)) begin
      why = $sformatf("'%s' cannot be negative", text);
      return 1'b0;
    end
    mag_i = mag_i * scale_ps;
    if ((mag_i >> 32'd64) != 128'd0) begin
      why = $sformatf("'%s' overflows 64-bit picosecond range", text);
      return 1'b0;
    end
    out_ps = mag_i[32'd63:0];
    return 1'b1;
  end
  if (!m_std_pa_parse_real(num_part, num_real, why) || (num_real < 0.0)) begin
    why = $sformatf("'%s' has invalid non-negative numeric prefix", text);
    return 1'b0;
  end
  out_ps = m_std_pa_u64_t'(num_real * real'(scale_ps));
  return 1'b1;
endfunction : m_std_pa_parse_time_ps

//------------------------------------------------------------------------------
// Class: std_uvm_plusarg
//
// Static facade providing typed plusarg accessors, prefix whitelisting,
// unused-plusarg detection with Levenshtein suggestions, and summary reporting.
//------------------------------------------------------------------------------
class std_uvm_plusarg;

  static protected std_uvm_plusarg_entry_s m_specs[string]; // uvmcheck:waive SV-PRF-006 -- startup registry
  static protected string              m_spec_order[$];
  static protected string              m_allowed_prefixes[$];
  static protected string              m_allowed_args[$];
  static protected bit                 m_prefixes_init = 1'b0;

  // Function: get_u32
  //
  // Reads unsigned 32-bit plusarg ~name~, returning ~dflt~ when absent or
  // invalid. Enforces [~min_val~:~max_val~] bounds and records ~help~.
  extern static function int unsigned get_u32(
    string       name,
    int unsigned dflt    = 0,
    int unsigned min_val = 0,
    int unsigned max_val = 32'hFFFF_FFFF,
    string       help    = ""
  );

  // Function: get_i64
  //
  // Reads signed 64-bit plusarg ~name~, returning ~dflt~ when absent or
  // invalid. Enforces [~min_val~:~max_val~] bounds and records ~help~.
  extern static function longint get_i64(
    string  name,
    longint dflt    = 0,
    longint min_val = -64'sh7FFF_FFFF_FFFF_FFFF,
    longint max_val = 64'sh7FFF_FFFF_FFFF_FFFF,
    string  help    = ""
  );

  // Function: get_u64
  //
  // Reads unsigned 64-bit plusarg ~name~ (decimal, 0x/'h hex, 0b/'b binary,
  // 0o/'o octal, '_' separators), returning ~dflt~ when absent or invalid.
  extern static function longint unsigned get_u64(
    string           name,
    longint unsigned dflt = 0,
    string           help = ""
  );

  // Function: get_bool
  //
  // Reads boolean plusarg ~name~. Bare ~+NAME~ evaluates to 1. ~+NAME=val~
  // accepts 1/0/true/false/yes/no/on/off (case-insensitive).
  extern static function bit get_bool(
    string name,
    bit    dflt = 1'b0,
    string help = ""
  );

  // Function: get_string
  //
  // Reads string plusarg ~+NAME=val~, returning ~dflt~ when absent.
  extern static function string get_string(
    string name,
    string dflt = "",
    string help = ""
  );

  // Function: get_real
  //
  // Reads floating-point plusarg ~+NAME=val~, returning ~dflt~ when absent
  // or malformed.
  extern static function real get_real(
    string name,
    real   dflt = 0.0,
    string help = ""
  );

  // Function: get_time_ps
  //
  // Reads time plusarg ~+NAME=<num><ps|ns|us|ms|s>~ and returns exact
  // picoseconds, or ~dflt_ps~ when absent or invalid.
  extern static function longint unsigned get_time_ps(
    string           name,
    longint unsigned dflt_ps = 0,
    string           help    = ""
  );

  // Function: get_time
  //
  // Reads time plusarg ~+NAME=<num><ps|ns|us|ms|s>~ scaled into the 1ns
  // package timescale, returning ~dflt~ when absent or invalid.
  extern static function time get_time(
    string name,
    time   dflt = 0,
    string help = ""
  );

  // Function: get_list
  //
  // Splits ~+NAME=a,b,c~ by ~sep~ into trimmed non-empty tokens in ~out~.
  extern static function void get_list(
    string       name,
    ref string   out[$],
    input string sep = ","
  );

  // Function: allow_prefix
  //
  // Whitelists all command-line plusargs beginning with ~+<prefix>~ so
  // <check_unused> ignores them.
  extern static function void allow_prefix(string prefix);

  // Function: allow_arg
  //
  // Whitelists a specific command-line plusarg ~+<name>~ without querying it.
  extern static function void allow_arg(string name);

  // Function: check_unused
  //
  // Scans <uvm_cmdline_processor::get_plusargs> and flags any unqueried
  // plusarg as ~STD_PLUSARG~ error (or warning when ~as_error~ is 0) with a
  // Levenshtein suggestion against registered specs. Returns unused count.
  extern static function int check_unused(bit as_error = 1'b1);

  // Function: report
  //
  // Formats and prints a UVM table of all queried plusargs, effective values,
  // defaults, and sources (~default~ vs ~cmdline~) at verbosity ~verb~.
  extern static function void report(uvm_verbosity verb = UVM_LOW);

  // Function: reset
  //
  // Clears recorded specs and custom allowlists while preserving built-in
  // simulator prefixes.
  extern static function void reset();

  // Function: edit_distance
  //
  // Computes Levenshtein edit distance between strings ~a~ and ~b~.
  extern static function int edit_distance(string a, string b);

  // Function: closest_match
  //
  // Returns the closest string in ~candidates~ to ~target~ within edit
  // distance budget, or empty string if none is close enough.
  extern static function string closest_match(
    string           target,
    const ref string candidates[$]
  );

  extern static function bit m_fetch_val_arg(
    string        name,
    string        kind,
    string        dflt_text,
    string        help,
    output string raw
  );

  extern static function void m_lookup_cli(
    string        name,
    output bit    has_bare,
    output bit    has_val,
    output string val
  );

  extern static function void m_record_spec(
    string spec_name,
    string spec_kind,
    string default_text,
    string effective_text,
    bit    is_cli,
    string help_text
  );

  extern static function void m_fail_spec(
    string spec_name,
    string spec_kind,
    string fallback_text,
    string help_text,
    string err_msg
  );

  extern static protected function void m_init_prefixes();
  extern static protected function void m_get_raw_plusargs(ref string plusargs[$]);
  extern static protected function bit m_fetch_int128_arg(
    string               name,
    string               kind,
    string               dflt_text,
    string               help,
    output bit           neg,
    output logic [127:0] mag,
    output string        raw
  );
  extern static protected function longint m_get_bounded_int(
    string  name,
    string  kind,
    longint dflt,
    longint min_val,
    longint max_val,
    string  help
  );
  extern static protected function bit m_is_true_str(string norm);
  extern static protected function bit m_is_false_str(string norm);
  extern static protected function string m_extract_plusarg_name(string raw);
  extern static protected function bit m_is_ignored_arg(string arg_name);

endclass : std_uvm_plusarg

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes built-in simulator and UVM plusarg prefixes.
function void std_uvm_plusarg::m_init_prefixes();
  if (m_prefixes_init) begin
    return;
  end
  m_prefixes_init = 1'b1;
  m_allowed_prefixes.push_back("UVM_");
  m_allowed_prefixes.push_back("uvm_");
  m_allowed_prefixes.push_back("ntb_");
  m_allowed_prefixes.push_back("vcs");
  m_allowed_prefixes.push_back("xm");
  m_allowed_prefixes.push_back("verilator+");
  m_allowed_prefixes.push_back("SEED");
  m_allowed_prefixes.push_back("seed");
endfunction : m_init_prefixes

// Fetches command-line plusargs from UVM's processor in one centralized call.
function void std_uvm_plusarg::m_get_raw_plusargs(ref string plusargs[$]);
  uvm_cmdline_processor clp = uvm_cmdline_processor::get_inst();
  clp.get_plusargs(plusargs); // uvmcheck:waive UVM-CFG-006 -- plusarg library
endfunction : m_get_raw_plusargs

// Scans command-line plusargs for +<name> or +<name>=<val> (last wins).
function void std_uvm_plusarg::m_lookup_cli(
  string        name,
  output bit    has_bare,
  output bit    has_val,
  output string val
);
  string plusargs[$];
  int    nlen = name.len();

  m_init_prefixes();
  has_bare = 1'b0;
  has_val  = 1'b0;
  val      = "";
  m_get_raw_plusargs(plusargs);

  foreach (plusargs[i]) begin
    string raw = plusargs[i];
    if ((raw.len() > 1) && (m_std_pa_char(raw, 0) == 8'h2b)) begin
      string body = raw.substr(1, raw.len() - 1);
      if (body == name) begin
        has_bare = 1'b1;
        has_val  = 1'b0;
        val      = "";
      end else if ((body.len() > nlen) &&
                   (body.substr(0, nlen - 1) == name) &&
                   (m_std_pa_char(body, nlen) == 8'h3d)) begin
        has_val  = 1'b1;
        has_bare = 1'b0;
        val      = (body.len() > (nlen + 1)) ? body.substr(nlen + 1, body.len() - 1) : "";
      end
    end
  end
endfunction : m_lookup_cli

// Inserts or updates a registry entry in deterministic registration order.
function void std_uvm_plusarg::m_record_spec(
  string spec_name,
  string spec_kind,
  string default_text,
  string effective_text,
  bit    is_cli,
  string help_text
);
  std_uvm_plusarg_entry_t entry;
  if (!m_specs.exists(spec_name)) begin
    m_spec_order.push_back(spec_name);
  end else if (help_text == "") begin
    entry     = m_specs[spec_name];
    help_text = entry.help;
  end
  entry.name        = spec_name;
  entry.kind        = spec_kind;
  entry.dflt_str    = default_text;
  entry.actual_str  = effective_text;
  entry.from_cli    = is_cli;
  entry.help        = help_text;
  m_specs[spec_name] = entry;
endfunction : m_record_spec

// Emits a STD_PLUSARG error and records fallback_text as the effective value.
function void std_uvm_plusarg::m_fail_spec(
  string spec_name,
  string spec_kind,
  string fallback_text,
  string help_text,
  string err_msg
);
  string eff = fallback_text;
  uvm_report_error("STD_PLUSARG", err_msg, UVM_NONE);
  m_record_spec(spec_name, spec_kind, fallback_text, eff, 1'b1, help_text);
endfunction : m_fail_spec

// Looks up a value-bearing plusarg and handles bare/absent cases uniformly.
function bit std_uvm_plusarg::m_fetch_val_arg(
  string        name,
  string        kind,
  string        dflt_text,
  string        help,
  output string raw
);
  bit    has_bare;
  bit    has_val;
  string eff = dflt_text;

  m_lookup_cli(name, has_bare, has_val, raw);
  if (has_bare) begin
    m_fail_spec(name, kind, dflt_text, help,
      $sformatf("+%s requires '=<val>' (%s); using default '%s'", name, kind, dflt_text));
    return 1'b0;
  end
  if (!has_val) begin
    m_record_spec(name, kind, dflt_text, eff, 1'b0, help);
    return 1'b0;
  end
  return 1'b1;
endfunction : m_fetch_val_arg

// Fetches and parses a 128-bit integer plusarg, reporting syntax errors.
function bit std_uvm_plusarg::m_fetch_int128_arg(
  string               name,
  string               kind,
  string               dflt_text,
  string               help,
  output bit           neg,
  output logic [127:0] mag,
  output string        raw
);
  string why;
  neg = 1'b0;
  mag = 128'd0;
  if (!m_fetch_val_arg(name, kind, dflt_text, help, raw)) begin
    return 1'b0;
  end
  if (!m_std_pa_parse_int128(raw, neg, mag, why)) begin
    m_fail_spec(name, kind, dflt_text, help,
      $sformatf("+%s=%s is not a valid %s (%s); using default %s",
        name, raw, kind, why, dflt_text));
    return 1'b0;
  end
  return 1'b1;
endfunction : m_fetch_int128_arg

// Shared signed/unsigned bounded integer reader used by get_u32 and get_i64.
function longint std_uvm_plusarg::m_get_bounded_int(
  string  name,
  string  kind,
  longint dflt,
  longint min_val,
  longint max_val,
  string  help
);
  string        raw;
  bit           neg;
  logic [127:0] mag;
  longint       res;
  string        dflt_text = $sformatf("%0d", dflt);
  logic [127:0] sign_lim  = (128'd1 << 32'd63);

  if (!m_fetch_int128_arg(name, kind, dflt_text, help, neg, mag, raw)) begin
    return dflt;
  end
  if ((!neg && (mag >= sign_lim)) || (neg && (mag > sign_lim))) begin
    m_fail_spec(name, kind, dflt_text, help,
      $sformatf("+%s=%s overflows %s range; using default %0d", name, raw, kind, dflt));
    return dflt;
  end
  res = neg ? -longint'(mag[32'd63:0]) : longint'(mag[32'd63:0]);
  if ((res < min_val) || (res > max_val)) begin
    m_fail_spec(name, kind, dflt_text, help,
      $sformatf("+%s=%s (%0d) outside [%0d:%0d]; using default %0d",
        name, raw, res, min_val, max_val, dflt));
    return dflt;
  end
  m_record_spec(name, kind, dflt_text, $sformatf("%0d", res), 1'b1, help);
  return res;
endfunction : m_get_bounded_int

// Reads unsigned 32-bit plusarg name with [min_val:max_val] bounds checking.
function int unsigned std_uvm_plusarg::get_u32(
  string       name,
  int unsigned dflt    = 0,
  int unsigned min_val = 0,
  int unsigned max_val = 32'hFFFF_FFFF,
  string       help    = ""
);
  longint res;
  res = m_get_bounded_int(
    name, "u32",
    longint'({32'd0, dflt}),
    longint'({32'd0, min_val}),
    longint'({32'd0, max_val}),
    help
  );
  return res[32'd31:0];
endfunction : get_u32

// Reads signed 64-bit plusarg name with [min_val:max_val] bounds checking.
function longint std_uvm_plusarg::get_i64(
  string  name,
  longint dflt    = 0,
  longint min_val = -64'sh7FFF_FFFF_FFFF_FFFF,
  longint max_val = 64'sh7FFF_FFFF_FFFF_FFFF,
  string  help    = ""
);
  return m_get_bounded_int(name, "i64", dflt, min_val, max_val, help);
endfunction : get_i64

// Reads unsigned 64-bit plusarg name supporting decimal, hex, binary, octal, and '_'.
function longint unsigned std_uvm_plusarg::get_u64(
  string           name,
  longint unsigned dflt = 0,
  string           help = ""
);
  string           raw;
  bit              neg;
  logic [127:0]    mag;
  longint unsigned res;
  string           dflt_text = $sformatf("0x%0h", dflt);

  if (!m_fetch_int128_arg(name, "u64", dflt_text, help, neg, mag, raw)) begin
    return dflt;
  end
  if ((neg && (mag != 128'd0)) || ((mag >> 32'd64) != 128'd0)) begin
    m_fail_spec(name, "u64", dflt_text, help,
      $sformatf("+%s=%s overflows 64-bit unsigned range; using default %s",
        name, raw, dflt_text));
    return dflt;
  end
  res = mag[32'd63:0];
  m_record_spec(name, "u64", dflt_text, $sformatf("0x%0h", res), 1'b1, help);
  return res;
endfunction : get_u64

// Returns 1 when lowercase string norm encodes boolean true.
function bit std_uvm_plusarg::m_is_true_str(string norm);
  if (norm.len() == 1) begin
    byte unsigned ch = m_std_pa_char(norm, 0);
    return (ch == 8'h31) || (ch == 8'h74) || (ch == 8'h79);
  end
  return (norm == "true") || (norm == "yes") || (norm == "on");
endfunction : m_is_true_str

// Returns 1 when lowercase string norm encodes boolean false.
function bit std_uvm_plusarg::m_is_false_str(string norm);
  if (norm.len() == 1) begin
    byte unsigned ch = m_std_pa_char(norm, 0);
    return (ch == 8'h30) || (ch == 8'h66) || (ch == 8'h6e);
  end
  return (norm == "false") || (norm == "no") || (norm == "off");
endfunction : m_is_false_str

// Reads boolean plusarg name (+NAME or +NAME=1/0/true/false/yes/no/on/off).
function bit std_uvm_plusarg::get_bool(
  string name,
  bit    dflt = 1'b0,
  string help = ""
);
  bit    has_bare;
  bit    has_val;
  string raw;
  string norm;
  bit    res       = dflt;
  string dflt_text = dflt ? "1" : "0";
  string eff_dflt  = dflt_text;

  m_lookup_cli(name, has_bare, has_val, raw);
  if (has_bare) begin
    m_record_spec(name, "bool", dflt_text, "1", 1'b1, help);
    return 1'b1;
  end
  if (!has_val) begin
    m_record_spec(name, "bool", dflt_text, eff_dflt, 1'b0, help);
    return dflt;
  end

  norm = m_std_pa_trim(raw).tolower();
  if (m_is_true_str(norm)) begin
    res = 1'b1;
  end else if (m_is_false_str(norm)) begin
    res = 1'b0;
  end else begin
    m_fail_spec(name, "bool", dflt_text, help,
      $sformatf("+%s=%s is not a valid boolean (expected 1/0/true/false/yes/no/on/off)",
        name, raw));
    return dflt;
  end

  m_record_spec(name, "bool", dflt_text, res ? "1" : "0", 1'b1, help);
  return res;
endfunction : get_bool

// Reads string plusarg +<name>=<val>.
function string std_uvm_plusarg::get_string(
  string name,
  string dflt = "",
  string help = ""
);
  string raw;
  if (!m_fetch_val_arg(name, "string", dflt, help, raw)) begin
    return dflt;
  end
  m_record_spec(name, "string", dflt, raw, 1'b1, help);
  return raw;
endfunction : get_string

// Reads floating-point plusarg +<name>=<val>.
function real std_uvm_plusarg::get_real(
  string name,
  real   dflt = 0.0,
  string help = ""
);
  string raw;
  real   res;
  string why;
  string dflt_text = $sformatf("%g", dflt);

  if (!m_fetch_val_arg(name, "real", dflt_text, help, raw)) begin
    return dflt;
  end
  if (!m_std_pa_parse_real(raw, res, why)) begin
    m_fail_spec(name, "real", dflt_text, help,
      $sformatf("+%s=%s invalid (%s); using default %s", name, raw, why, dflt_text));
    return dflt;
  end

  m_record_spec(name, "real", dflt_text, $sformatf("%g", res), 1'b1, help);
  return res;
endfunction : get_real

// Reads time plusarg +<name>=<num><ps|ns|us|ms|s> into exact picoseconds.
function longint unsigned std_uvm_plusarg::get_time_ps(
  string           name,
  longint unsigned dflt_ps = 0,
  string           help    = ""
);
  string           raw;
  longint unsigned res_ps;
  string           why;
  string           dflt_text = $sformatf("%0dps", dflt_ps);

  if (!m_fetch_val_arg(name, "time_ps", dflt_text, help, raw)) begin
    return dflt_ps;
  end
  if (!m_std_pa_parse_time_ps(raw, res_ps, why)) begin
    m_fail_spec(name, "time_ps", dflt_text, help,
      $sformatf("+%s=%s invalid (%s); using default %s", name, raw, why, dflt_text));
    return dflt_ps;
  end

  m_record_spec(name, "time_ps", dflt_text, $sformatf("%0dps", res_ps), 1'b1, help);
  return res_ps;
endfunction : get_time_ps

// Reads time plusarg +<name>=<num><ps|ns|us|ms|s> into 1ns package timescale.
function time std_uvm_plusarg::get_time(
  string name,
  time   dflt = 0,
  string help = ""
);
  string           raw;
  longint unsigned res_ps;
  string           why;
  time             res_ns;
  string           dflt_text = $sformatf("%0dns", longint'(dflt));

  if (!m_fetch_val_arg(name, "time", dflt_text, help, raw)) begin
    return dflt;
  end
  if (!m_std_pa_parse_time_ps(raw, res_ps, why)) begin
    m_fail_spec(name, "time", dflt_text, help,
      $sformatf("+%s=%s invalid (%s); using default %s", name, raw, why, dflt_text));
    return dflt;
  end
  if ((res_ps % 64'd1000) != 64'd0) begin
    m_fail_spec(name, "time", dflt_text, help,
      $sformatf("+%s=%s (%0dps) has sub-1ns resolution; use get_time_ps() or >=1ns multiple",
        name, raw, res_ps));
    return dflt;
  end

  res_ns = res_ps / 64'd1000;
  m_record_spec(name, "time", dflt_text, $sformatf("%0dns", longint'(res_ns)), 1'b1, help);
  return res_ns;
endfunction : get_time

// Splits +<name>=<items> on sep into trimmed non-empty elements in out[$].
function void std_uvm_plusarg::get_list(
  string       name,
  ref string   out[$],
  input string sep = ","
);
  string        raw;
  byte unsigned delim     = 8'h2c;
  int           start_idx = 0;

  out.delete();
  if (sep != "") begin
    delim = m_std_pa_char(sep, 0);
  end
  if (!m_fetch_val_arg(name, "list", "", "", raw)) begin
    return;
  end

  for (int i = 0; i <= raw.len(); i++) begin
    if ((i == raw.len()) || (m_std_pa_char(raw, i) == delim)) begin
      string tok = (i > start_idx) ? m_std_pa_trim(raw.substr(start_idx, i - 1)) : "";
      if (tok != "") begin
        out.push_back(tok);
      end
      start_idx = i + 1;
    end
  end
  m_record_spec(name, "list", "", raw, 1'b1, "");
endfunction : get_list

// Whitelists all command-line plusargs beginning with +<prefix>.
function void std_uvm_plusarg::allow_prefix(string prefix);
  m_init_prefixes();
  foreach (m_allowed_prefixes[i]) begin
    if (m_allowed_prefixes[i] == prefix) begin
      return;
    end
  end
  m_allowed_prefixes.push_back(prefix);
endfunction : allow_prefix

// Whitelists a specific command-line plusarg +<name>.
function void std_uvm_plusarg::allow_arg(string name);
  m_init_prefixes();
  foreach (m_allowed_args[i]) begin
    if (m_allowed_args[i] == name) begin
      return;
    end
  end
  m_allowed_args.push_back(name);
endfunction : allow_arg

// Extracts the switch name between leading '+' and optional '='.
function string std_uvm_plusarg::m_extract_plusarg_name(string raw);
  string body;
  if ((raw.len() <= 1) || (m_std_pa_char(raw, 0) != 8'h2b)) begin
    return "";
  end
  body = raw.substr(1, raw.len() - 1);
  for (int c = 0; c < body.len(); c++) begin
    if (m_std_pa_char(body, c) == 8'h3d) begin
      return (c > 0) ? body.substr(0, c - 1) : "";
    end
  end
  return body;
endfunction : m_extract_plusarg_name

// Checks whether arg_name is registered or matches allowed args/prefixes.
function bit std_uvm_plusarg::m_is_ignored_arg(string arg_name);
  if (m_specs.exists(arg_name)) begin
    return 1'b1;
  end
  foreach (m_allowed_args[i]) begin
    if (m_allowed_args[i] == arg_name) begin
      return 1'b1;
    end
  end
  foreach (m_allowed_prefixes[i]) begin
    string pfx = m_allowed_prefixes[i];
    if ((pfx != "") && (arg_name.len() >= pfx.len()) &&
        (arg_name.substr(0, pfx.len() - 1) == pfx)) begin
      return 1'b1;
    end
  end
  return 1'b0;
endfunction : m_is_ignored_arg

// Computes Levenshtein edit distance between strings a and b.
function int std_uvm_plusarg::edit_distance(string a, string b);
  int prev[$];
  int curr[$];

  for (int j = 0; j <= b.len(); j++) begin
    prev.push_back(j);
  end
  for (int i = 1; i <= a.len(); i++) begin
    byte unsigned ca = m_std_pa_char(a, i - 1);
    curr.delete();
    curr.push_back(i);
    for (int j = 1; j <= b.len(); j++) begin
      int cost = (ca == m_std_pa_char(b, j - 1)) ? 0 : 1;
      int best = prev[j] + 1;
      if ((curr[j - 1] + 1) < best) begin
        best = curr[j - 1] + 1;
      end
      if ((prev[j - 1] + cost) < best) begin
        best = prev[j - 1] + cost;
      end
      curr.push_back(best);
    end
    prev = curr;
  end
  return prev[b.len()];
endfunction : edit_distance

// Finds closest string in candidates to target within edit-distance budget.
function string std_uvm_plusarg::closest_match(
  string           target,
  const ref string candidates[$]
);
  string t_low;
  int    budget;
  int    best;
  string res = "";

  t_low  = target.tolower();
  budget = 1 + (target.len() / 32'sd2);
  if (budget < 32'sd3) begin
    budget = 32'sd3;
  end
  best = budget + 1;

  foreach (candidates[i]) begin
    int dist_val = edit_distance(t_low, candidates[i].tolower());
    if ((dist_val < best) || ((dist_val == best) && (candidates[i] < res))) begin
      best = dist_val;
      res  = candidates[i];
    end
  end
  return res;
endfunction : closest_match

// Flags unqueried command-line plusargs with Levenshtein hints against m_specs.
function int std_uvm_plusarg::check_unused(bit as_error = 1'b1);
  string plusargs[$];
  int    unused_cnt = 0;

  m_init_prefixes();
  m_get_raw_plusargs(plusargs);

  foreach (plusargs[i]) begin
    string arg_name = m_extract_plusarg_name(plusargs[i]);
    string hint;
    string msg;
    if ((arg_name == "") || m_is_ignored_arg(arg_name)) begin
      continue;
    end
    hint = closest_match(arg_name, m_spec_order);
    msg  = (hint != "")
      ? $sformatf("Unrecognized plusarg '%s'; did you mean +%s?", plusargs[i], hint)
      : $sformatf("Unrecognized plusarg '%s' (not queried by testbench)", plusargs[i]);
    if (as_error) begin
      uvm_report_error("STD_PLUSARG", msg, UVM_NONE);
    end else begin
      uvm_report_warning("STD_PLUSARG", msg, UVM_NONE);
    end
    unused_cnt++;
  end
  return unused_cnt;
endfunction : check_unused

// Prints formatted UVM table of queried plusargs, effective values, and sources.
function void std_uvm_plusarg::report(uvm_verbosity verb = UVM_LOW);
  string rows[$];
  rows.push_back("\n--------------------------------------------------------------------------------");
  rows.push_back($sformatf("%-22s %-8s %-18s %-14s %-8s %s",
    "PLUSARG", "KIND", "VALUE", "DEFAULT", "SOURCE", "HELP"));
  rows.push_back("--------------------------------------------------------------------------------");

  foreach (m_spec_order[i]) begin
    string key = m_spec_order[i];
    if (m_specs.exists(key)) begin
      std_uvm_plusarg_entry_t e = m_specs[key];
      rows.push_back($sformatf("+%-21s %-8s %-18s %-14s %-8s %s",
        e.name, e.kind, e.actual_str, e.dflt_str,
        e.from_cli ? "cmdline" : "default", e.help));
    end
  end
  rows.push_back("--------------------------------------------------------------------------------");
  uvm_report_info("STD_PLUSARG", m_std_pa_join(rows, 0, rows.size() - 1, "\n"), verb);
endfunction : report

// Clears recorded specs and custom allowlists while preserving default prefixes.
function void std_uvm_plusarg::reset();
  m_specs.delete();
  m_spec_order.delete();
  m_allowed_args.delete();
  m_allowed_prefixes.delete();
  m_prefixes_init = 1'b0;
  m_init_prefixes();
endfunction : reset

`endif // STD_UVM_PLUSARG_SVH
