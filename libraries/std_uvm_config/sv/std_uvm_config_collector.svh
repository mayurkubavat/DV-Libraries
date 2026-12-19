//------------------------------------------------------------------------------
//
// CLASS: std_uvm_config_collector
//
// Custom <uvm_table_printer> that harvests `uvm_field_* metadata from a
// <uvm_object> via <uvm_object::sprint> without formatting text output.
//
// CONTRACT
//   * [cfg.collect] Records root-level FM_INT, FM_ENUM, FM_STRING, FM_REAL,
//     and FM_OBJECT declarations while keeping nested objects unflattened,
//     and populates settable (!UVM_READONLY) via UVM_CHECK_FIELDS.
//
// Example:
//| std_uvm_config_field_t fields[$];
//| std_uvm_config_collector::collect(cfg, fields);
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_CONFIG_COLLECTOR_SVH
`define STD_UVM_CONFIG_COLLECTOR_SVH

//------------------------------------------------------------------------------
// Class: std_uvm_config_collector
//
// Non-formatting <uvm_table_printer> subclass used by <std_uvm_config> to inspect
// field-macro declarations and read back post-write values.
//------------------------------------------------------------------------------
class std_uvm_config_collector extends uvm_table_printer;

  `uvm_object_utils(std_uvm_config_collector)

  protected std_uvm_config_field_t m_fields[$];
  protected int             m_depth       = 0;
  protected int             m_array_depth = 0;

  // Function: new
  //
  // Creates a new collector printer instance named ~name~.
  extern function new(string name = "std_uvm_config_collector");

  // Function: collect
  //
  // Populates ~out~ with all root-level field-macro descriptors declared on
  // ~obj~, including writeability (~!UVM_READONLY~).
  extern static function void collect(
    uvm_object          obj,
    ref std_uvm_config_field_t out[$]
  );

  // Function: find_field
  //
  // Collects current state of ~obj~ and writes the descriptor for ~field_name~
  // into ~found_field~, returning 1 when present or 0 otherwise.
  extern static function bit find_field(
    uvm_object             obj,
    string                 field_name,
    output std_uvm_config_field_t found_field
  );

  // Function: flush
  //
  // Resets captured fields and recursion depth before a fresh sprint pass.
  extern virtual function void flush();

  // Function: emit
  //
  // Returns an empty string without formatting table output.
  extern virtual function string emit();

  // Function: print_object
  //
  // Traverses the root object at depth 0 and records nested <uvm_object>
  // handles as ~FM_OBJECT~ without flattening their child fields.
  extern virtual function void print_object(
    string     name,
    uvm_object value,
    byte       scope_separator = "."
  );

  // Function: print_array_header
  //
  // Enters array scope so element callbacks are not mistaken for scalar fields.
  extern virtual function void print_array_header(
    string name,
    int    size,
    string arraytype       = "array",
    byte   scope_separator = "."
  );

  // Function: print_array_footer
  //
  // Exits array scope opened by <print_array_header>.
  extern virtual function void print_array_footer(int size = 0);

  // Function: print_field
  //
  // Captures integral fields (~FM_INT~) and unmapped enum ordinals (~FM_ENUM~
  // with ~named == 0~).
  extern virtual function void print_field(
    string          name,
    uvm_bitstream_t value,
    int             size,
    uvm_radix_enum  radix           = UVM_NORADIX,
    byte            scope_separator = ".",
    string          type_name       = ""
  );

  // Function: print_field_int
  //
  // Captures 64-bit integral fields by delegating to <print_field>.
  extern virtual function void print_field_int(
    string         name,
    uvm_integral_t value,
    int            size,
    uvm_radix_enum radix           = UVM_NORADIX,
    byte           scope_separator = ".",
    string         type_name       = ""
  );

  // Function: print_generic
  //
  // Captures named enumeration fields (~FM_ENUM~ with ~named == 1~).
  extern virtual function void print_generic(
    string name,
    string type_name,
    int    size,
    string value,
    byte   scope_separator = "."
  );

  // Function: print_string
  //
  // Captures string fields (~FM_STRING~).
  extern virtual function void print_string(
    string name,
    string value,
    byte   scope_separator = "."
  );

  // Function: print_real
  //
  // Captures real fields (~FM_REAL~).
  extern virtual function void print_real(
    string name,
    real   value,
    byte   scope_separator = "."
  );

  extern protected function void m_push_desc(std_uvm_config_field_t desc);
  extern static protected function void m_mark_settable(
    uvm_object          obj,
    ref std_uvm_config_field_t fields[$]
  );

endclass : std_uvm_config_collector

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Constructs the collector printer.
function std_uvm_config_collector::new(string name = "std_uvm_config_collector");
  super.new(name);
endfunction : new

// Appends one descriptor when at root scalar depth.
function void std_uvm_config_collector::m_push_desc(std_uvm_config_field_t desc);
  if ((m_depth == 1) && (m_array_depth == 0) && (desc.name != "")) begin
    m_fields.push_back(desc);
  end
endfunction : m_push_desc

// Clears state prior to printing.
function void std_uvm_config_collector::flush();
  super.flush();
  m_fields.delete();
  m_depth       = 0;
  m_array_depth = 0;
endfunction : flush

// Suppresses string table formatting during sprint().
function string std_uvm_config_collector::emit();
  return "";
endfunction : emit

// Recurses into root object at depth 0 and records child objects at depth > 0.
function void std_uvm_config_collector::print_object(
  string     name,
  uvm_object value,
  byte       scope_separator = "."
);
  if (m_depth == 0) begin
    m_depth = 1;
    super.print_object(name, value, scope_separator);
    m_depth = 0;
    return;
  end
  begin
    std_uvm_config_field_t desc;
    desc.name      = name;
    desc.kind      = FM_OBJECT;
    desc.bits      = 0;
    desc.type_name = (value != null) ? value.get_type_name() : "uvm_object";
    desc.ival      = '0;
    desc.sval      = "";
    desc.rval      = 0.0;
    desc.named     = 1'b0;
    desc.settable  = 1'b1;
    desc.sub       = value;
    m_push_desc(desc);
  end
endfunction : print_object

// Tracks entry into array/queue field printing.
function void std_uvm_config_collector::print_array_header(
  string name,
  int    size,
  string arraytype       = "array",
  byte   scope_separator = "."
);
  m_array_depth++;
endfunction : print_array_header

// Tracks exit from array/queue field printing.
function void std_uvm_config_collector::print_array_footer(int size = 0);
  if (m_array_depth > 0) begin
    m_array_depth--;
  end
endfunction : print_array_footer

// Records integral fields or unnamed enum ordinals.
function void std_uvm_config_collector::print_field(
  string          name,
  uvm_bitstream_t value,
  int             size,
  uvm_radix_enum  radix           = UVM_NORADIX,
  byte            scope_separator = ".",
  string          type_name       = ""
);
  std_uvm_config_field_t desc;
  bit             is_plain_int;

  is_plain_int   = (type_name == "") || (type_name == "integral");
  desc.name      = name;
  desc.kind      = is_plain_int ? FM_INT : FM_ENUM;
  desc.bits      = size;
  desc.type_name = is_plain_int ? "integral" : type_name;
  if ((size > 0) && (size < $bits(uvm_bitstream_t))) begin
    desc.ival = value & ((uvm_bitstream_t'(1) << size) - 1);
  end else begin
    desc.ival = value;
  end
  desc.sval      = is_plain_int ? "" : $sformatf("%0d", value);
  desc.rval      = 0.0;
  desc.named     = 1'b0;
  desc.settable  = 1'b1;
  desc.sub       = null;
  m_push_desc(desc);
endfunction : print_field

// Delegates 64-bit integral prints to print_field.
function void std_uvm_config_collector::print_field_int(
  string         name,
  uvm_integral_t value,
  int            size,
  uvm_radix_enum radix           = UVM_NORADIX,
  byte           scope_separator = ".",
  string         type_name       = ""
);
  uvm_bitstream_t wide_val;
  wide_val = uvm_bitstream_t'(value);
  print_field(name, wide_val, size, radix, scope_separator, type_name);
endfunction : print_field_int

// Records named enum fields emitted via print_generic.
function void std_uvm_config_collector::print_generic(
  string name,
  string type_name,
  int    size,
  string value,
  byte   scope_separator = "."
);
  std_uvm_config_field_t desc;
  desc.name      = name;
  desc.kind      = FM_ENUM;
  desc.bits      = size;
  desc.type_name = type_name;
  desc.ival      = '0;
  desc.sval      = value;
  desc.rval      = 0.0;
  desc.named     = 1'b1;
  desc.settable  = 1'b1;
  desc.sub       = null;
  m_push_desc(desc);
endfunction : print_generic

// Records string fields emitted via print_string.
function void std_uvm_config_collector::print_string(
  string name,
  string value,
  byte   scope_separator = "."
);
  std_uvm_config_field_t desc;
  desc.name      = name;
  desc.kind      = FM_STRING;
  desc.bits      = 0;
  desc.type_name = "string";
  desc.ival      = '0;
  desc.sval      = value;
  desc.rval      = 0.0;
  desc.named     = 1'b0;
  desc.settable  = 1'b1;
  desc.sub       = null;
  m_push_desc(desc);
endfunction : print_string

// Records real fields emitted via print_real.
function void std_uvm_config_collector::print_real(
  string name,
  real   value,
  byte   scope_separator = "."
);
  std_uvm_config_field_t desc;
  desc.name      = name;
  desc.kind      = FM_REAL;
  desc.bits      = 32'sd64;
  desc.type_name = "real";
  desc.ival      = '0;
  desc.sval      = "";
  desc.rval      = value;
  desc.named     = 1'b0;
  desc.settable  = 1'b1;
  desc.sub       = null;
  m_push_desc(desc);
endfunction : print_real

// Marks fields settable using UVM_CHECK_FIELDS (or 1 under UVM 1.2).
function void std_uvm_config_collector::m_mark_settable(
  uvm_object          obj,
  ref std_uvm_config_field_t fields[$]
);
`ifdef UVM_VERSION_1_2
  if (obj != null) begin
    foreach (fields[i]) begin
      fields[i].settable = 1'b1;
    end
  end
`else
  uvm_field_op                    op;
  uvm_queue#(uvm_acs_name_struct) names;
  string                          writable_names[$];

  op    = uvm_field_op::m_get_available_op();
  names = new("std_cfg_names");
  op.set(UVM_CHECK_FIELDS, null, names);
  obj.do_execute_op(op);
  op.m_recycle();

  while (names.size() > 0) begin
    uvm_acs_name_struct item = names.pop_front();
    if (item.name != "") begin
      writable_names.push_back(item.name);
    end
  end

  foreach (fields[i]) begin
    bit ok = 1'b0;
    foreach (writable_names[j]) begin
      if (writable_names[j] == fields[i].name) begin
        ok = 1'b1;
        break;
      end
    end
    fields[i].settable = ok;
  end
`endif
endfunction : m_mark_settable

// Collects all root-level field descriptors on obj via obj.sprint(collector).
function void std_uvm_config_collector::collect(
  uvm_object          obj,
  ref std_uvm_config_field_t out[$]
);
  std_uvm_config_collector collector;
  out.delete();
  if (obj == null) begin
    return;
  end
  collector = new("std_uvm_config_collector");
  void'(obj.sprint(collector));
  m_mark_settable(obj, collector.m_fields);
  out = collector.m_fields;
endfunction : collect

// Looks up a single field's current post-write state on obj.
function bit std_uvm_config_collector::find_field(
  uvm_object             obj,
  string                 field_name,
  output std_uvm_config_field_t found_field
);
  std_uvm_config_field_t now[$];
  std_uvm_config_field_t empty_field;
  found_field = empty_field;
  collect(obj, now);
  foreach (now[i]) begin
    if (now[i].name == field_name) begin
      found_field = now[i];
      return 1'b1;
    end
  end
  return 1'b0;
endfunction : find_field

`endif // STD_UVM_CONFIG_COLLECTOR_SVH
