//------------------------------------------------------------------------------
//
// CLASS: std_uvm_config
//
// Validated UVM configuration applier and unused-resource auditor built on
// <uvm_resource_pool> and <std_uvm_config_collector> without custom meta-switches.
//
// CONTRACT
//   * [cfg.apply] Resolves overrides from standard +uvm_set_config_int,
//     +uvm_set_config_bitstream, +uvm_set_config_string, and uvm_config_db
//     entries in precedence order across primary and fallback scopes.
//   * [cfg.validate] Checks UVM_READONLY, integral bit-width bounds, enum
//     member names/ordinals, string/real readback, and marks resources read.
//   * [cfg.unused] check_all_used upgrades unread UVM resources to
//     STD_CFG_UNUSED errors with Levenshtein hints against registered fields.
//
// Example:
//| void'(std_uvm_config::apply(m_cfg, this));
//| void'(std_uvm_config::check_all_used(1));
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_CONFIG_SVH
`define STD_UVM_CONFIG_SVH

// Package-internal helper packing a signed/unsigned integral resource value.
function automatic bit m_std_cfg_pack_int(
  uvm_bitstream_t           ival,
  bit                       is_neg,
  output std_uvm_config_rsrc_val_t out_val
);
  std_uvm_config_rsrc_val_t empty_val;
  out_val               = empty_val;
  out_val.kind          = STD_RSRC_INT;
  out_val.ival          = ival;
  out_val.is_signed_neg = is_neg;
  return 1'b1;
endfunction : m_std_cfg_pack_int

// Package-internal single-cast reader for uvm_resource#(uvm_bitstream_t).
function automatic bit m_std_cfg_read_bitstream(
  uvm_resource_base       rsrc,
  uvm_component           cntxt,
  output std_uvm_config_rsrc_val_t out_val
);
  uvm_resource#(uvm_bitstream_t) typed_rsrc;
  uvm_bitstream_t                raw_v;
  if (!$cast(typed_rsrc, rsrc)) begin
    return 1'b0;
  end
  raw_v = typed_rsrc.read(cntxt);
  return m_std_cfg_pack_int(raw_v, (raw_v < 0), out_val);
endfunction : m_std_cfg_read_bitstream

// Package-internal single-cast reader for uvm_resource#(uvm_integral_t).
function automatic bit m_std_cfg_read_integral(
  uvm_resource_base       rsrc,
  uvm_component           cntxt,
  output std_uvm_config_rsrc_val_t out_val
);
  uvm_resource#(uvm_integral_t) typed_rsrc;
  uvm_integral_t                raw_v;
  if (!$cast(typed_rsrc, rsrc)) begin
    return 1'b0;
  end
  raw_v = typed_rsrc.read(cntxt);
  return m_std_cfg_pack_int(uvm_bitstream_t'(raw_v), (raw_v < 0), out_val);
endfunction : m_std_cfg_read_integral

// Package-internal single-cast reader for uvm_resource#(int).
function automatic bit m_std_cfg_read_int(
  uvm_resource_base       rsrc,
  uvm_component           cntxt,
  output std_uvm_config_rsrc_val_t out_val
);
  uvm_resource#(int) typed_rsrc;
  int                raw_v;
  if (!$cast(typed_rsrc, rsrc)) begin
    return 1'b0;
  end
  raw_v = typed_rsrc.read(cntxt);
  return m_std_cfg_pack_int(uvm_bitstream_t'(raw_v), (raw_v < 0), out_val);
endfunction : m_std_cfg_read_int

// Package-internal single-cast reader for uvm_resource#(int unsigned).
function automatic bit m_std_cfg_read_uint(
  uvm_resource_base       rsrc,
  uvm_component           cntxt,
  output std_uvm_config_rsrc_val_t out_val
);
  uvm_resource#(int unsigned) typed_rsrc;
  int unsigned                raw_v;
  if (!$cast(typed_rsrc, rsrc)) begin
    return 1'b0;
  end
  raw_v = typed_rsrc.read(cntxt);
  return m_std_cfg_pack_int(uvm_bitstream_t'({32'd0, raw_v}), 1'b0, out_val);
endfunction : m_std_cfg_read_uint

// Package-internal single-cast reader for uvm_resource#(string).
function automatic bit m_std_cfg_read_string(
  uvm_resource_base       rsrc,
  uvm_component           cntxt,
  output std_uvm_config_rsrc_val_t out_val
);
  uvm_resource#(string) typed_rsrc;
  std_uvm_config_rsrc_val_t    empty_val;
  out_val = empty_val;
  if (!$cast(typed_rsrc, rsrc)) begin
    return 1'b0;
  end
  out_val.kind = STD_RSRC_STR;
  out_val.sval = typed_rsrc.read(cntxt);
  return 1'b1;
endfunction : m_std_cfg_read_string

// Package-internal single-cast reader for uvm_resource#(real).
function automatic bit m_std_cfg_read_real(
  uvm_resource_base       rsrc,
  uvm_component           cntxt,
  output std_uvm_config_rsrc_val_t out_val
);
  uvm_resource#(real) typed_rsrc;
  std_uvm_config_rsrc_val_t  empty_val;
  out_val = empty_val;
  if (!$cast(typed_rsrc, rsrc)) begin
    return 1'b0;
  end
  out_val.kind = STD_RSRC_REAL;
  out_val.rval = typed_rsrc.read(cntxt);
  return 1'b1;
endfunction : m_std_cfg_read_real

// Package-internal dispatcher reading a matched resource without $cast ladders.
function automatic bit m_std_cfg_extract_rsrc(
  uvm_resource_base       rsrc,
  uvm_component           cntxt,
  output std_uvm_config_rsrc_val_t out_val
);
  if (m_std_cfg_read_bitstream(rsrc, cntxt, out_val)) begin
    return 1'b1;
  end
  if (m_std_cfg_read_integral(rsrc, cntxt, out_val)) begin
    return 1'b1;
  end
  if (m_std_cfg_read_int(rsrc, cntxt, out_val)) begin
    return 1'b1;
  end
  if (m_std_cfg_read_uint(rsrc, cntxt, out_val)) begin
    return 1'b1;
  end
  if (m_std_cfg_read_string(rsrc, cntxt, out_val)) begin
    return 1'b1;
  end
  if (m_std_cfg_read_real(rsrc, cntxt, out_val)) begin
    return 1'b1;
  end
  return 1'b0;
endfunction : m_std_cfg_extract_rsrc

// Package-internal unescaper turning UVM regex scope '/^a\.b$/' into 'a.b'.
function automatic string m_std_cfg_clean_scope(string raw_scope);
  string s;
  int    n;
  string parts[$];
  int    i = 0;

  s = raw_scope;
  n = s.len();
  if ((n >= 32'sd4) && (s.substr(0, 1) == "/^") && (s.substr(n - 32'sd2, n - 1) == "$/")) begin
    s = (n > 32'sd4) ? s.substr(32'sd2, n - 32'sd3) : "";
  end
  while (i < s.len()) begin
    byte unsigned c0 = m_std_pa_char(s, i);
    if ((c0 == 8'h5c) && ((i + 1) < s.len())) begin
      parts.push_back(s.substr(i + 1, i + 1));
      i += 32'sd2;
    end else if ((c0 == 8'h2e) && ((i + 1) < s.len()) &&
                 (m_std_pa_char(s, i + 1) == 8'h2a)) begin
      parts.push_back("*");
      i += 32'sd2;
    end else begin
      parts.push_back(s.substr(i, i));
      i++;
    end
  end
  return m_std_pa_join(parts, 0, parts.size() - 1, "");
endfunction : m_std_cfg_clean_scope

//------------------------------------------------------------------------------
// Class: std_uvm_config
//
// Static configuration applier and unused-resource checker for UVM objects
// and components.
//------------------------------------------------------------------------------
class std_uvm_config;

  static protected string m_known_pairs[$];
  static protected string m_known_fields[$];

  // Function: apply
  //
  // Applies matching <uvm_resource_pool> overrides to field-macro properties
  // on ~obj~ within ~cntxt~ (and optional ~sub_scope~), validating read-only
  // status, integral bit widths, enum names/ordinals, and post-write readback.
  // Returns the count of fields overridden.
  extern static function int apply(
    uvm_object    obj,
    uvm_component cntxt,
    string        sub_scope = ""
  );

  // Function: register_field
  //
  // Records ~(scope, field_name)~ in the known-target whitelist used by
  // <check_all_used> for Levenshtein typo suggestions.
  extern static function void register_field(string scope, string field_name);

  // Function: suggest_target
  //
  // Computes a Levenshtein typo suggestion for ~(scope, field_name)~ against
  // registered configuration targets.
  extern static function string suggest_target(string scope, string field_name);

  // Function: check_all_used
  //
  // Scans <uvm_resource_pool::find_unused_resources> and reports every unread
  // resource as ~STD_CFG_UNUSED~ error (or warning when ~as_error~ is 0) with
  // a Levenshtein hint. Returns unread resource count.
  extern static function int check_all_used(bit as_error = 1'b1);

  // Function: reset
  //
  // Clears the registered ~(scope, field_name)~ whitelist.
  extern static function void reset();

  extern static protected function void m_compute_scopes(
    uvm_object    obj,
    uvm_component cntxt,
    string        sub_scope,
    output string primary_scope,
    output string fallback_scope
  );
  extern static protected function uvm_resource_base m_lookup_highest(
    string scope,
    string field_name
  );
  extern static protected function bit m_int_fits_width(
    std_uvm_config_rsrc_val_t rval,
    int                bits
  );
  extern static protected function bit m_apply_int(
    uvm_object         obj,
    string             scope,
    std_uvm_config_field_t    fm,
    std_uvm_config_rsrc_val_t rval
  );
  extern static protected function void m_restore_enum(
    uvm_object      obj,
    std_uvm_config_field_t fm
  );
  extern static protected function bit m_apply_enum(
    uvm_object         obj,
    string             scope,
    std_uvm_config_field_t    fm,
    std_uvm_config_rsrc_val_t rval
  );
  extern static protected function bit m_apply_string(
    uvm_object         obj,
    string             scope,
    std_uvm_config_field_t    fm,
    std_uvm_config_rsrc_val_t rval
  );
  extern static protected function bit m_apply_real(
    uvm_object         obj,
    string             scope,
    std_uvm_config_field_t    fm,
    std_uvm_config_rsrc_val_t rval
  );
  extern static protected function bit m_apply_field(
    uvm_object        obj,
    uvm_component     cntxt,
    string            scope,
    std_uvm_config_field_t   fm,
    uvm_resource_base rsrc
  );
  extern static protected function void m_ensure_rsrc_dbg(uvm_resource_pool rp);
  extern static protected function string m_get_rsrc_scope(
    uvm_resource_pool rp,
    uvm_resource_base rsrc
  );

endclass : std_uvm_config

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Appends unique (scope, field_name) and field_name entries to the whitelist.
function void std_uvm_config::register_field(string scope, string field_name);
  string pair_key;
  if (field_name == "") begin
    return;
  end
  pair_key = (scope != "") ? {scope, ",", field_name} : field_name;
  foreach (m_known_pairs[i]) begin
    if (m_known_pairs[i] == pair_key) begin
      return;
    end
  end
  m_known_pairs.push_back(pair_key);

  foreach (m_known_fields[i]) begin
    if (m_known_fields[i] == field_name) begin
      return;
    end
  end
  m_known_fields.push_back(field_name);
endfunction : register_field

// Clears registered configuration targets.
function void std_uvm_config::reset();
  m_known_pairs.delete();
  m_known_fields.delete();
endfunction : reset

// Computes primary and fallback UVM scopes for obj under cntxt.
function void std_uvm_config::m_compute_scopes(
  uvm_object    obj,
  uvm_component cntxt,
  string        sub_scope,
  output string primary_scope,
  output string fallback_scope
);
  string cntxt_name = (cntxt != null) ? cntxt.get_full_name() : "";
  string obj_name   = (obj != null) ? obj.get_name() : "";

  fallback_scope = "";
  if (sub_scope != "") begin
    primary_scope  = (cntxt_name != "") ? {cntxt_name, ".", sub_scope} : sub_scope;
    fallback_scope = (primary_scope != cntxt_name) ? cntxt_name : "";
    return;
  end
  if ((cntxt != null) && (obj == cntxt)) begin
    primary_scope = cntxt_name;
    return;
  end
  if (obj_name != "") begin
    primary_scope  = (cntxt_name != "") ? {cntxt_name, ".", obj_name} : obj_name;
    fallback_scope = (primary_scope != cntxt_name) ? cntxt_name : "";
    return;
  end
  primary_scope = cntxt_name;
endfunction : m_compute_scopes

// Returns highest-precedence resource matching (scope, field_name), or null.
function uvm_resource_base std_uvm_config::m_lookup_highest(
  string scope,
  string field_name
);
  uvm_resource_pool         rp = uvm_resource_pool::get();
  uvm_resource_types::rsrc_q_t q;

  q = rp.lookup_name(scope, field_name, null, 0);
  if ((q == null) || (q.size() == 0)) begin
    return null;
  end
  uvm_resource_pool::sort_by_precedence(q);
  return q.get(0);
endfunction : m_lookup_highest

// Checks whether rval.ival fits within an integral field of width bits.
function bit std_uvm_config::m_int_fits_width(
  std_uvm_config_rsrc_val_t rval,
  int                bits
);
  if ((bits <= 0) || (bits >= $bits(uvm_bitstream_t))) begin
    return 1'b1;
  end
  if (rval.is_signed_neg) begin
    logic [$bits(uvm_bitstream_t)-1:0] abs_mag;
    logic [$bits(uvm_bitstream_t)-1:0] min_mag;
    if (bits < 32'sd2) begin
      return 1'b0;
    end
    abs_mag = $unsigned(-rval.ival);
    min_mag = ($unsigned(uvm_bitstream_t'(1)) << (bits - 1));
    return (abs_mag <= min_mag);
  end
  return (($unsigned(rval.ival) >> bits) == '0);
endfunction : m_int_fits_width

// Validates width, writes FM_INT via set_int_local, and verifies readback.
function bit std_uvm_config::m_apply_int(
  uvm_object         obj,
  string             scope,
  std_uvm_config_field_t    fm,
  std_uvm_config_rsrc_val_t rval
);
  std_uvm_config_field_t back;
  uvm_bitstream_t expected;
  uvm_bitstream_t parsed_int;

  if (rval.kind == STD_RSRC_STR) begin
    bit           neg;
    logic [127:0] mag;
    string        why;
    if (!m_std_pa_parse_int128(rval.sval, neg, mag, why)) begin
      uvm_report_error("STD_CFG",
        $sformatf("%s.%s: invalid integer string '%s' (%s)", scope, fm.name, rval.sval, why),
        UVM_NONE);
      return 1'b0;
    end
    parsed_int          = neg ? -uvm_bitstream_t'(mag) : uvm_bitstream_t'(mag);
    rval.kind           = STD_RSRC_INT;
    rval.ival           = parsed_int;
    rval.is_signed_neg  = neg && (mag != 128'd0);
  end else if (rval.kind != STD_RSRC_INT) begin
    uvm_report_error("STD_CFG",
      $sformatf("%s.%s: incompatible resource type for %0d-bit integral field",
        scope, fm.name, fm.bits), UVM_NONE);
    return 1'b0;
  end

  if (!m_int_fits_width(rval, fm.bits)) begin
    uvm_report_error("STD_CFG",
      $sformatf("%s.%s: value %0d (0x%0h) overflows %0d-bit field width",
        scope, fm.name, rval.ival, $unsigned(rval.ival), fm.bits), UVM_NONE);
    return 1'b0;
  end

  obj.set_int_local(fm.name, rval.ival, 1'b0);
  if ((fm.bits > 0) && (fm.bits < $bits(uvm_bitstream_t))) begin
    expected = rval.ival & ((uvm_bitstream_t'(1) << fm.bits) - 1);
  end else begin
    expected = rval.ival;
  end
  if (!std_uvm_config_collector::find_field(obj, fm.name, back) || (back.ival != expected)) begin
    uvm_report_error("STD_CFG",
      $sformatf("%s.%s: readback mismatch after set_int_local", scope, fm.name), UVM_NONE);
    return 1'b0;
  end
  return 1'b1;
endfunction : m_apply_int

// Restores prior enum value when a candidate write fails validation.
function void std_uvm_config::m_restore_enum(
  uvm_object      obj,
  std_uvm_config_field_t fm
);
  if (fm.named) begin
    obj.set_string_local(fm.name, fm.sval, 1'b0);
  end else begin
    obj.set_int_local(fm.name, fm.ival, 1'b0);
  end
endfunction : m_restore_enum

// Validates enum member name or ordinal and verifies post-write named readback.
function bit std_uvm_config::m_apply_enum(
  uvm_object         obj,
  string             scope,
  std_uvm_config_field_t    fm,
  std_uvm_config_rsrc_val_t rval
);
  std_uvm_config_field_t back;

  if (rval.kind == STD_RSRC_STR) begin
    string trimmed = m_std_pa_trim(rval.sval);
    obj.set_string_local(fm.name, trimmed, 1'b0);
    if (std_uvm_config_collector::find_field(obj, fm.name, back) &&
        back.named && (back.sval == trimmed)) begin
      return 1'b1;
    end
    m_restore_enum(obj, fm);
    uvm_report_error("STD_CFG",
      $sformatf("%s.%s: '%s' is not a valid %s enum member name",
        scope, fm.name, trimmed, fm.type_name), UVM_NONE);
    return 1'b0;
  end

  if (rval.kind == STD_RSRC_INT) begin
    if (!m_int_fits_width(rval, fm.bits)) begin
      uvm_report_error("STD_CFG",
        $sformatf("%s.%s: ordinal %0d overflows %s width (%0d bits)",
          scope, fm.name, rval.ival, fm.type_name, fm.bits), UVM_NONE);
      return 1'b0;
    end
    obj.set_int_local(fm.name, rval.ival, 1'b0);
    if (std_uvm_config_collector::find_field(obj, fm.name, back) && back.named) begin
      return 1'b1;
    end
    m_restore_enum(obj, fm);
    uvm_report_error("STD_CFG",
      $sformatf("%s.%s: ordinal %0d is not a legal %s enum member",
        scope, fm.name, rval.ival, fm.type_name), UVM_NONE);
    return 1'b0;
  end

  uvm_report_error("STD_CFG",
    $sformatf("%s.%s: incompatible resource type for enum %s", scope, fm.name, fm.type_name),
    UVM_NONE);
  return 1'b0;
endfunction : m_apply_enum

// Writes FM_STRING via set_string_local and verifies readback.
function bit std_uvm_config::m_apply_string(
  uvm_object         obj,
  string             scope,
  std_uvm_config_field_t    fm,
  std_uvm_config_rsrc_val_t rval
);
  std_uvm_config_field_t back;
  if (rval.kind != STD_RSRC_STR) begin
    uvm_report_error("STD_CFG",
      $sformatf("%s.%s: expected string resource for string field", scope, fm.name), UVM_NONE);
    return 1'b0;
  end
  obj.set_string_local(fm.name, rval.sval, 1'b0);
  if (!std_uvm_config_collector::find_field(obj, fm.name, back) || (back.sval != rval.sval)) begin
    uvm_report_error("STD_CFG",
      $sformatf("%s.%s: readback mismatch after set_string_local", scope, fm.name), UVM_NONE);
    return 1'b0;
  end
  return 1'b1;
endfunction : m_apply_string

// Writes FM_REAL and verifies bit-exact IEEE-754 readback via $realtobits.
function bit std_uvm_config::m_apply_real(
  uvm_object         obj,
  string             scope,
  std_uvm_config_field_t    fm,
  std_uvm_config_rsrc_val_t rval
);
  std_uvm_config_field_t back;
  real            target_real;

  if (rval.kind == STD_RSRC_REAL) begin
    target_real = rval.rval;
  end else if (rval.kind == STD_RSRC_STR) begin
    string why;
    if (!m_std_pa_parse_real(rval.sval, target_real, why)) begin
      uvm_report_error("STD_CFG",
        $sformatf("%s.%s: invalid real string '%s' (%s)", scope, fm.name, rval.sval, why),
        UVM_NONE);
      return 1'b0;
    end
  end else begin
    uvm_report_error("STD_CFG",
      $sformatf("%s.%s: expected real or numeric-string resource for real field", scope, fm.name),
      UVM_NONE);
    return 1'b0;
  end

`ifdef UVM_VERSION_1_2
  obj.set_int_local(fm.name, uvm_bitstream_t'($realtobits(target_real)), 1'b0);
`else
  begin
    uvm_resource#(real) tmp_rsrc = new(fm.name);
    tmp_rsrc.write(target_real);
    obj.set_local(tmp_rsrc);
  end
`endif

  if (!std_uvm_config_collector::find_field(obj, fm.name, back) ||
      ($realtobits(back.rval) != $realtobits(target_real))) begin
    uvm_report_error("STD_CFG",
      $sformatf("%s.%s: readback mismatch on real field", scope, fm.name), UVM_NONE);
    return 1'b0;
  end
  return 1'b1;
endfunction : m_apply_real

// Extracts rsrc (marking it read) and applies it to fm on obj.
function bit std_uvm_config::m_apply_field(
  uvm_object        obj,
  uvm_component     cntxt,
  string            scope,
  std_uvm_config_field_t   fm,
  uvm_resource_base rsrc
);
  std_uvm_config_rsrc_val_t rval;

  if (!m_std_cfg_extract_rsrc(rsrc, cntxt, rval)) begin
    uvm_report_error("STD_CFG",
      $sformatf("%s.%s: unsupported uvm_resource specialization", scope, fm.name), UVM_NONE);
    return 1'b0;
  end
  if (!fm.settable) begin
    uvm_report_error("STD_CFG",
      $sformatf("%s.%s: cannot override UVM_READONLY field", scope, fm.name), UVM_NONE);
    return 1'b0;
  end

  case (fm.kind)
    FM_INT:    return m_apply_int(obj, scope, fm, rval);
    FM_ENUM:   return m_apply_enum(obj, scope, fm, rval);
    FM_STRING: return m_apply_string(obj, scope, fm, rval);
    FM_REAL:   return m_apply_real(obj, scope, fm, rval);
    FM_OBJECT: return 1'b0;
    default:   return 1'b0;
  endcase
endfunction : m_apply_field

// Applies all matching UVM config resources to obj (and non-null child objects).
function int std_uvm_config::apply(
  uvm_object    obj,
  uvm_component cntxt,
  string        sub_scope = ""
);
  std_uvm_config_field_t fields[$];
  string          primary_scope;
  string          fallback_scope;
  int             applied_cnt = 0;

  if (obj == null) begin
    return 0;
  end
  m_compute_scopes(obj, cntxt, sub_scope, primary_scope, fallback_scope);
  std_uvm_config_collector::collect(obj, fields);

  foreach (fields[i]) begin
    std_uvm_config_field_t   fm = fields[i];
    uvm_resource_base rsrc;
    string            hit_scope;

    register_field(primary_scope, fm.name);
    if (fallback_scope != "") begin
      register_field(fallback_scope, fm.name);
    end

    if (fm.kind == FM_OBJECT) begin
      if (fm.sub != null) begin
        string child_sub = (sub_scope != "") ? {sub_scope, ".", fm.name} :
                           ((obj != cntxt) && (obj.get_name() != "")) ?
                           {obj.get_name(), ".", fm.name} : fm.name;
        applied_cnt += apply(fm.sub, cntxt, child_sub);
      end
      continue;
    end

    hit_scope = primary_scope;
    rsrc      = m_lookup_highest(primary_scope, fm.name);
    if ((rsrc == null) && (fallback_scope != "")) begin
      hit_scope = fallback_scope;
      rsrc      = m_lookup_highest(fallback_scope, fm.name);
    end
    if (rsrc != null) begin
      if (m_apply_field(obj, cntxt, hit_scope, fm, rsrc)) begin
        applied_cnt++;
      end
    end
  end
  return applied_cnt;
endfunction : apply

// Computes closest registered (scope, field) or field hint for an unused entry.
function string std_uvm_config::suggest_target(string scope, string field_name);
  string clean_s;
  string query_pair;
  string pair_hint;
  string fld_hint;

  clean_s    = m_std_cfg_clean_scope(scope);
  query_pair = (clean_s != "") ? {clean_s, ",", field_name} : field_name;
  pair_hint  = std_uvm_plusarg::closest_match(query_pair, m_known_pairs);
  if (pair_hint != "") begin
    return pair_hint;
  end
  fld_hint = std_uvm_plusarg::closest_match(field_name, m_known_fields);
  if (fld_hint != "") begin
    return $sformatf("field '%s'", fld_hint);
  end
  return "";
endfunction : suggest_target

// Guards UVM 2020.3.1 find_unused_resources against null dbg on default writes.
function void std_uvm_config::m_ensure_rsrc_dbg(uvm_resource_pool rp);
`ifndef UVM_VERSION_1_2
  foreach (rp.rtab[rname]) begin
    foreach (rp.rtab[rname].value[idx]) begin
      uvm_resource_base rb = rp.rtab[rname].value[idx];
      if ((rb != null) && (rb.dbg == null)) begin
        rb.record_write_access(uvm_root::get()); // uvmcheck:waive UVM-API-001 -- Accellera unused-resource audit
      end
    end
  end
`else
  if (rp == null) begin
    return;
  end
`endif
endfunction : m_ensure_rsrc_dbg

// Reads scope pattern from rsrc across UVM 1.2 and IEEE 1800.2.
function string std_uvm_config::m_get_rsrc_scope(
  uvm_resource_pool rp,
  uvm_resource_base rsrc
);
  string scope_s = "";
`ifdef UVM_VERSION_1_2
  if (rp != null) begin
    scope_s = rsrc.get_scope();
  end
`else
  void'(rp.get_scope(rsrc, scope_s));
`endif
  return scope_s;
endfunction : m_get_rsrc_scope

// Reports unread UVM resources as STD_CFG_UNUSED with Levenshtein hints.
function int std_uvm_config::check_all_used(bit as_error = 1'b1);
  uvm_resource_pool            rp = uvm_resource_pool::get();
  uvm_resource_types::rsrc_q_t unused_q;
  int                          unused_cnt = 0;

  m_ensure_rsrc_dbg(rp);
  unused_q = rp.find_unused_resources(); // uvmcheck:waive UVM-API-001 -- spec-mandated unused-resource audit
  if (unused_q == null) begin
    return 0;
  end

  for (int i = 0; i < unused_q.size(); i++) begin
    uvm_resource_base rsrc = unused_q.get(i);
    string            raw_scope;
    string            clean_s;
    string            rname;
    string            hint;
    string            msg;

    if (rsrc == null) begin
      continue;
    end
    rname     = rsrc.get_name();
    raw_scope = m_get_rsrc_scope(rp, rsrc);
    clean_s   = m_std_cfg_clean_scope(raw_scope);
    hint      = suggest_target(raw_scope, rname);
    msg       = $sformatf("Unused config resource scope='%s' field='%s'%s",
      clean_s, rname,
      (hint != "") ? $sformatf(" (did you mean %s?)", hint) : "");
    if (as_error) begin
      uvm_report_error("STD_CFG_UNUSED", msg, UVM_NONE);
    end else begin
      uvm_report_warning("STD_CFG_UNUSED", msg, UVM_NONE);
    end
    unused_cnt++;
  end
  return unused_cnt;
endfunction : check_all_used

`endif // STD_UVM_CONFIG_SVH
