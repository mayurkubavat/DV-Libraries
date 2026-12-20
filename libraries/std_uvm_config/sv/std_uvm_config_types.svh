//------------------------------------------------------------------------------
//
// FILE: std_uvm_config_types.svh
//
// Field descriptor types and CONTRACT specification for <std_uvm_config_pkg>.
//
// CONTRACT
//   * [cfg.collect] std_uvm_config_collector collects `uvm_field_* declarations
//     (FM_INT, FM_ENUM, FM_STRING, FM_REAL, FM_OBJECT) via obj.sprint()
//     at root depth 0 without flattening nested uvm_object fields, and marks
//     settable (!UVM_READONLY) via UVM_CHECK_FIELDS (with UVM 1.2 fallback).
//   * [cfg.scope] std_uvm_config::apply resolves primary scope from sub_scope,
//     cntxt.get_full_name(), or {cntxt.get_full_name(), ".", obj.get_name()},
//     and checks cntxt.get_full_name() as fallback scope when distinct.
//   * [cfg.bridge] Bridges uvm_resource#(uvm_bitstream_t), uvm_resource#(int),
//     uvm_resource#(int unsigned), uvm_resource#(string), and
//     uvm_resource#(real), marking matched resources read via read(cntxt).
//   * [cfg.readonly] Rejects writes to UVM_READONLY fields with STD_CFG error.
//   * [cfg.int_width] Rejects integral values exceeding fm.bits width bounds
//     with STD_CFG error instead of silent truncation, writes via
//     set_int_local, and verifies readback.
//   * [cfg.enum] Accepts string member names (validated via set_string_local
//     and named readback) or legal integral ordinals (validated via
//     set_int_local and named readback), undoing and reporting STD_CFG error
//     on invalid enum names or ordinals.
//   * [cfg.str_real] Applies FM_STRING and FM_REAL overrides and verifies
//     readback (comparing reals via $realtobits).
//   * [cfg.db] std_uvm_config_db#(T)::get fetches typed handles from uvm_config_db
//     (fatal on missing), and get_opt returns a caller-supplied default.
//   * [cfg.unused] std_uvm_config::check_all_used inspects find_unused_resources()
//     and reports unread resources as STD_CFG_UNUSED errors with Levenshtein
//     suggestions against registered (scope, field) pairs.
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_CONFIG_TYPES_SVH
`define STD_UVM_CONFIG_TYPES_SVH

//------------------------------------------------------------------------------
// Enum: std_uvm_config_kind_e
//
// Field kind classification discovered by <std_uvm_config_collector>.
//------------------------------------------------------------------------------
typedef enum {
  FM_INT,
  FM_ENUM,
  FM_STRING,
  FM_REAL,
  FM_OBJECT
} std_uvm_config_kind_e;

//------------------------------------------------------------------------------
// Enum: std_uvm_config_rsrc_kind_e
//
// Discriminant for typed UVM resources bridged by <std_uvm_config>.
//------------------------------------------------------------------------------
typedef enum {
  STD_RSRC_NONE,
  STD_RSRC_INT,
  STD_RSRC_STR,
  STD_RSRC_REAL
} std_uvm_config_rsrc_kind_e;

//------------------------------------------------------------------------------
// Struct: std_uvm_config_field_t
//
// Snapshot of a single UVM field-macro property on a <uvm_object>.
//------------------------------------------------------------------------------
typedef struct {
  string          name;
  std_uvm_config_kind_e  kind;
  int             bits;
  string          type_name;
  uvm_bitstream_t ival;
  string          sval;
  real            rval;
  bit             named;
  bit             settable;
  uvm_object      sub;
} std_uvm_config_field_t;

//------------------------------------------------------------------------------
// Struct: std_uvm_config_rsrc_val_t
//
// Unpacked value read from a matched <uvm_resource_base>.
//------------------------------------------------------------------------------
typedef struct {
  std_uvm_config_rsrc_kind_e kind;
  uvm_bitstream_t     ival;
  bit                 is_signed_neg;
  string              sval;
  real                rval;
} std_uvm_config_rsrc_val_t;

`endif // STD_UVM_CONFIG_TYPES_SVH
