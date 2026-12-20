//------------------------------------------------------------------------------
//
// CLASS: std_irq_item
//
// Parameterized <uvm_sequence_item> broadcast on <std_irq_monitor::ap> for new
// pending assertions (`STD_IRQ_EV_ASSERT`), software W1C clears
// (`STD_IRQ_EV_CLEAR`), and same-cycle `hw_set` + `sw_w1c` collisions
// (`STD_IRQ_EV_RACE`).
//
// CONTRACT
//   * [item.fields] Carries `kind`, `vec_idx`, `status`, `pending`, `irq_out`,
//     `service_cycles`, and `cycle` for an `N`-vector interrupt controller.
//   * [item.uvm] Implements `do_copy`, `do_compare`, and `convert2string`
//     directly with zero `uvm_field_*` macros.
//
//------------------------------------------------------------------------------

`ifndef STD_IRQ_ITEM_SVH
`define STD_IRQ_ITEM_SVH

//------------------------------------------------------------------------------
// Class: std_irq_item
//
// Parameterized interrupt event transaction item for `N`-vector controllers.
//------------------------------------------------------------------------------
class std_irq_item #(int unsigned N = 32'd16) extends uvm_sequence_item;

  `uvm_object_param_utils(std_irq_item #(N))

  const static string type_name = "std_irq_item";

  std_irq_event_e  kind           = STD_IRQ_EV_ASSERT;
  int unsigned     vec_idx        = 32'd0;
  logic [N-1:0]    status         = '0;
  logic [N-1:0]    pending        = '0;
  logic            irq_out        = 1'b0;
  int unsigned     service_cycles = 32'd0;
  longint unsigned cycle          = 64'd0;

  // Function: new
  //
  // Creates an interrupt event item named ~name~ with deterministic defaults.
  extern function new(string name = "std_irq_item");

  // Function: get_type_name
  //
  // Returns the canonical class type name `"std_irq_item"`.
  virtual function string get_type_name();
    return type_name;
  endfunction : get_type_name

  // Function: init_event
  //
  // Populates all lifecycle event fields in a single call.
  extern virtual function void init_event(
    std_irq_event_e  ev_kind,
    int unsigned     idx,
    logic [N-1:0]    obs_status,
    logic [N-1:0]    obs_pending,
    logic            obs_irq_out,
    int unsigned     svc_cycles,
    longint unsigned obs_cycle
  );

  // Function: do_copy
  //
  // Deep-copies all event fields from ~rhs~ into this item.
  extern virtual function void do_copy(uvm_object rhs);

  // Function: do_compare
  //
  // Compares all event fields against ~rhs~ using four-state equality on bus
  // vectors (`status`, `pending`, `irq_out`).
  extern virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);

  // Function: convert2string
  //
  // Formats `cycle`, `kind`, `vec_idx`, `service_cycles`, `status`, `pending`,
  // and `irq_out` as a concise diagnostic string.
  extern virtual function string convert2string();

endclass : std_irq_item

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes interrupt event item fields to idle defaults.
function std_irq_item::new(string name = "std_irq_item");
  super.new(name);
  kind           = STD_IRQ_EV_ASSERT;
  vec_idx        = 32'd0;
  status         = '0;
  pending        = '0;
  irq_out        = 1'b0;
  service_cycles = 32'd0;
  cycle          = 64'd0;
endfunction : new

// Populates all lifecycle event fields in one call.
function void std_irq_item::init_event(
  std_irq_event_e  ev_kind,
  int unsigned     idx,
  logic [N-1:0]    obs_status,
  logic [N-1:0]    obs_pending,
  logic            obs_irq_out,
  int unsigned     svc_cycles,
  longint unsigned obs_cycle
);
  kind           = ev_kind;
  vec_idx        = idx;
  status         = obs_status;
  pending        = obs_pending;
  irq_out        = obs_irq_out;
  service_cycles = svc_cycles;
  cycle          = obs_cycle;
endfunction : init_event

// Copies all event fields from rhs into this item.
function void std_irq_item::do_copy(uvm_object rhs);
  std_irq_item #(N) rhs_t;
  super.do_copy(rhs);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    uvm_report_error("STD_IRQ_ITEM", "do_copy cast failed", UVM_NONE);
    return;
  end
  kind           = rhs_t.kind;
  vec_idx        = rhs_t.vec_idx;
  status         = rhs_t.status;
  pending        = rhs_t.pending;
  irq_out        = rhs_t.irq_out;
  service_cycles = rhs_t.service_cycles;
  cycle          = rhs_t.cycle;
endfunction : do_copy

// Compares item fields for exact four-state equality.
function bit std_irq_item::do_compare(uvm_object rhs, uvm_comparer comparer);
  std_irq_item #(N) rhs_t;
  bit               ok;
  ok = super.do_compare(rhs, comparer);
  if (!$cast(rhs_t, rhs) || (rhs_t == null)) begin
    return 1'b0;
  end
  return ok &&
         (kind == rhs_t.kind) &&
         (vec_idx == rhs_t.vec_idx) &&
         (status === rhs_t.status) &&
         (pending === rhs_t.pending) &&
         (irq_out === rhs_t.irq_out) &&
         (service_cycles == rhs_t.service_cycles) &&
         (cycle == rhs_t.cycle);
endfunction : do_compare

// Formats item fields for diagnostic logging.
function string std_irq_item::convert2string();
  return $sformatf(
    "cycle=%0d kind=%s vec=%0d svc_cycles=%0d status='h%0h pending='h%0h irq_out=%0b",
    cycle, kind.name(), vec_idx, service_cycles, status, pending, irq_out);
endfunction : convert2string

`endif // STD_IRQ_ITEM_SVH
