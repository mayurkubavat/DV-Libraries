//------------------------------------------------------------------------------
//
// CLASS: std_uvm_probe
//
// Parameterized typed whitebox probe handle providing type-safe glob lookup
// (<get>, <find>), zero-VPI live reads (<get_value>, <get_prev>), event-driven
// clock-edge waits (<wait_clk>, <wait_reset_done>, <wait_change>,
// <wait_value>), and optional UVM analysis-port streaming (`ap`).
//
// Example:
//| std_uvm_probe #(mxu_state_e) p;
//| p = std_uvm_probe #(mxu_state_e)::get("*u_mxu_ctrl.u_state_prb");
//| p.wait_reset_done(100);
//| p.wait_value(MXU_BUSY, 500);
//
// CONTRACT
//   * [probe.cast] <get> and <find> verify `$cast` from <std_uvm_probe_base> to
//     `std_uvm_probe #(T)` and report `STD_UVM_PROBE` `UVM_ERROR` if a bound
//     probe's parameterized signal type does not match `T`.
//   * [probe.ev_wait] <wait_change> and <wait_value> block on per-instance
//     transition events with zero per-cycle polling wakeups while `sig` is
//     steady, or time out cleanly after `timeout_cycles` clock edges.
//   * [probe.lazy_ap] `ap` (`uvm_analysis_port #(std_uvm_probe_item #(T))`) is
//     instantiated on `enable_analysis_port()` during `build_phase` and wired
//     in `connect_phase`, so time-0 static probe registration never races UVM
//     root construction.
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_PROBE_SVH
`define STD_UVM_PROBE_SVH

//------------------------------------------------------------------------------
// Class: std_uvm_probe
//
// Concrete per-instance typed probe handle populated by bound
// <std_uvm_probe_if #(T)> instances without nested interface classes or VPI.
//------------------------------------------------------------------------------
class std_uvm_probe #(type T = logic) extends std_uvm_probe_base;

  typedef T value_t;

  uvm_analysis_port #(std_uvm_probe_item #(T)) ap;

  protected T     m_cur_val;
  protected T     m_sampled_val;
  protected T     m_prev_val;
  protected bit   m_in_rst  = 1'b1;
  protected bit   m_has_unk = 1'b0;
  protected event m_clk_ev;
  protected event m_change_ev;

  // Function: new
  //
  // Initializes a typed probe handle for ~path~ with `$bits(T)` width.
  extern function new(string path, string type_label = "");

  // Function: get
  //
  // Looks up the unique bound `std_uvm_probe #(T)` matching ~glob~, reporting
  // `STD_UVM_PROBE` `UVM_ERROR` and returning `null` on missing, ambiguous, or
  // mismatched type `T`.
  extern static function std_uvm_probe #(T) get(string glob);

  // Function: find
  //
  // Populates ~out~ with all bound `std_uvm_probe #(T)` handles matching ~glob~
  // in sorted path order, reporting `STD_UVM_PROBE` error on any type mismatch.
  extern static function void find(
    string                 glob,
    ref std_uvm_probe #(T) out[$]
  );

  // Function: enable_analysis_port
  //
  // Constructs `ap` under ~parent~ (default `uvm_root::get()`) during
  // `build_phase` and enables transition item broadcasting.
  extern virtual function uvm_analysis_port #(std_uvm_probe_item #(T)) enable_analysis_port(
    string        port_name = "probe_ap",
    uvm_component parent    = null
  );

  // Function: set_publish_enabled
  //
  // Enables or disables transition broadcasting on `ap`.
  extern virtual function void set_publish_enabled(bit en);

  // Function: get_value
  //
  // Returns the live four-state value of the bound RTL signal `sig`.
  extern virtual function value_t get_value();

  // Function: get_prev
  //
  // Returns the previously sampled signal value prior to the latest transition.
  extern virtual function value_t get_prev();

  // Function: is_in_reset
  //
  // Returns `1` when the bound interface's `rst_n` input is asserted low.
  extern virtual function bit is_in_reset();

  // Function: has_unknown
  //
  // Returns `1` when the live bound signal currently contains any X or Z bit.
  extern virtual function bit has_unknown();

  // Function: format_value
  //
  // Formats the live bound signal value in hexadecimal for diagnostics.
  extern virtual function string format_value();

  // Task: wait_clk
  //
  // Waits for ~n_cycles~ positive edges of the bound probe's clock.
  extern virtual task wait_clk(int unsigned n_cycles = 32'd1);

  // Task: wait_reset_done
  //
  // Waits until `!is_in_reset()` at `@(posedge clk)`, bounded by optional
  // ~timeout_cycles~ (`0` = unbounded).
  extern virtual task wait_reset_done(int unsigned timeout_cycles = 32'd0);

  // Task: wait_change
  //
  // Waits for the next post-reset synchronous signal transition without per-cycle
  // polling wakeups, writing the sampled new value into ~new_val~.
  extern virtual task wait_change(
    output T            new_val,
    input  int unsigned timeout_cycles = 32'd0
  );

  // Task: wait_value
  //
  // Returns immediately if `!is_in_reset() && (get_value() === target)`, or
  // sleeps on transition events until the signal reaches ~target~ (or timeout).
  extern virtual task wait_value(
    T            target,
    int unsigned timeout_cycles = 32'd0
  );

  // Function: sync_live
  //
  // Updates continuous live mirror state from bound <std_uvm_probe_if>.
  extern function void sync_live(T cur_v, bit in_rst, bit has_unk);

  // Function: record_tick
  //
  // Records one `@(posedge clk)` tick and wakes clock-edge waiters.
  extern function void record_tick(T cur_v, bit in_rst, bit has_unk);

  // Function: record_reset
  //
  // Increments the active-low reset episode counter.
  extern function void record_reset();

  // Function: record_x
  //
  // Increments the post-reset X/Z sample counter.
  extern function void record_x();

  // Function: record_baseline
  //
  // Captures the initial post-reset baseline value `cur_v` and wakes waiters.
  extern function void record_baseline(T cur_v);

  // Function: record_transition
  //
  // Records a sampled transition from `prev_v` to `cur_v`, publishes on `ap`
  // when enabled, and wakes transition waiters.
  extern function void record_transition(T prev_v, T cur_v);

  // Function: record_steady
  //
  // Records an active post-reset clock sample with no signal transition.
  extern function void record_steady();

  extern protected task m_wait_pos_clk();
  extern protected task m_wait_change_ev();
  extern protected task m_wait_value_bounded(
    T            target,
    int unsigned timeout_cycles,
    output bit   matched
  );
  extern protected function void m_publish_change(
    longint unsigned cyc,
    T                prev_v,
    T                cur_v
  );

endclass : std_uvm_probe

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Initializes base metadata and deterministic signal defaults.
function std_uvm_probe::new(string path, string type_label = "");
  T init_v;
  super.new(path, $bits(T), type_label);
  m_cur_val     = init_v;
  m_sampled_val = init_v;
  m_prev_val    = init_v;
endfunction : new

// Returns live four-state signal value.
function std_uvm_probe::value_t std_uvm_probe::get_value();
  return m_cur_val;
endfunction : get_value

// Returns the last sampled pre-transition value.
function std_uvm_probe::value_t std_uvm_probe::get_prev();
  return m_prev_val;
endfunction : get_prev

// Returns live active-low reset status.
function bit std_uvm_probe::is_in_reset();
  return m_in_rst;
endfunction : is_in_reset

// Returns live X/Z status.
function bit std_uvm_probe::has_unknown();
  return m_has_unk;
endfunction : has_unknown

// Formats live signal value in hex.
function string std_uvm_probe::format_value();
  return $sformatf("'h%0h", m_cur_val);
endfunction : format_value

// Synchronizes continuous combinational signal/reset state.
function void std_uvm_probe::sync_live(T cur_v, bit in_rst, bit has_unk);
  m_cur_val = cur_v;
  m_in_rst  = in_rst;
  m_has_unk = has_unk;
endfunction : sync_live

// Records a rising clock edge and wakes clock waiters.
function void std_uvm_probe::record_tick(T cur_v, bit in_rst, bit has_unk);
  m_cur_val = cur_v;
  m_in_rst  = in_rst;
  m_has_unk = has_unk;
  m_cycle++;
  // uvmcheck:waive-next-line SV-RCE-001
  -> m_clk_ev;
endfunction : record_tick

// Increments reset episode count.
function void std_uvm_probe::record_reset();
  m_reset_count++;
endfunction : record_reset

// Increments X/Z sample count.
function void std_uvm_probe::record_x();
  m_x_count++;
endfunction : record_x

// Captures initial post-reset sample and notifies waiters.
function void std_uvm_probe::record_baseline(T cur_v);
  m_sample_count++;
  m_cur_val     = cur_v;
  m_sampled_val = cur_v;
  m_prev_val    = cur_v;
  // uvmcheck:waive-next-line SV-RCE-001
  -> m_change_ev;
endfunction : record_baseline

// Captures synchronous transition, broadcasts on ap, and wakes waiters.
function void std_uvm_probe::record_transition(T prev_v, T cur_v);
  m_sample_count++;
  m_change_count++;
  m_cur_val     = cur_v;
  m_sampled_val = cur_v;
  m_prev_val    = prev_v;
  m_publish_change(m_cycle, prev_v, cur_v);
  // uvmcheck:waive-next-line SV-RCE-001
  -> m_change_ev;
endfunction : record_transition

// Captures steady sample count.
function void std_uvm_probe::record_steady();
  m_sample_count++;
endfunction : record_steady

// Suspends until the next bound clock edge.
task std_uvm_probe::m_wait_pos_clk();
  @(m_clk_ev);
endtask : m_wait_pos_clk

// Suspends until the next bound transition edge.
task std_uvm_probe::m_wait_change_ev();
  @(m_change_ev);
endtask : m_wait_change_ev

// Resolves a single typed std_uvm_probe #(T) by glob.
function std_uvm_probe #(T) std_uvm_probe::get(string glob);
  std_uvm_probe_base base_h;
  std_uvm_probe #(T) typed_h;

  base_h = std_uvm_probe_registry::get_base(glob);
  if (base_h == null) begin
    return null;
  end
  if (!$cast(typed_h, base_h)) begin
    string msg;
    msg = $sformatf(
      "Type mismatch on probe '%s' (width=%0d, label='%s'): requested width=%0d",
      base_h.get_path(), base_h.get_width(), base_h.get_type_label(), $bits(T));
    uvm_report_error("STD_UVM_PROBE", msg, UVM_NONE);
    return null;
  end
  return typed_h;
endfunction : get

// Resolves all typed std_uvm_probe #(T) instances matching glob.
function void std_uvm_probe::find(
  string                 glob,
  ref std_uvm_probe #(T) out[$]
);
  std_uvm_probe_base base_q[$];
  out.delete();
  std_uvm_probe_registry::find_base(glob, base_q);
  foreach (base_q[i]) begin
    std_uvm_probe #(T) typed_h;
    if (!$cast(typed_h, base_q[i])) begin
      uvm_report_error("STD_UVM_PROBE",
        $sformatf("Type mismatch on probe '%s' (width=%0d) during find('%s') for width=%0d",
          base_q[i].get_path(), base_q[i].get_width(), glob, $bits(T)),
        UVM_NONE);
    end else begin
      out.push_back(typed_h);
    end
  end
endfunction : find

// Constructs ap under parent (or uvm_root) in build_phase and enables publishing.
function uvm_analysis_port #(std_uvm_probe_item #(T)) std_uvm_probe::enable_analysis_port(
  string        port_name = "probe_ap",
  uvm_component parent    = null
);
  if (ap == null) begin
    uvm_component eff_parent;
    eff_parent = (parent != null) ? parent : uvm_root::get();
    ap = new(port_name, eff_parent);
  end
  m_publish_enabled = 1'b1;
  return ap;
endfunction : enable_analysis_port

// Toggles transition publishing on ap.
function void std_uvm_probe::set_publish_enabled(bit en);
  if (en && (ap == null)) begin
    void'(enable_analysis_port({m_path, "_ap"}, null));
  end else begin
    m_publish_enabled = en;
  end
endfunction : set_publish_enabled

// Broadcasts a transition item on ap when enabled.
function void std_uvm_probe::m_publish_change(
  longint unsigned cyc,
  T                prev_v,
  T                cur_v
);
  if (m_publish_enabled && (ap != null)) begin
    std_uvm_probe_item #(T) item;
    item          = std_uvm_probe_item#(T)::type_id::create("item");
    item.path     = m_path;
    item.cycle    = cyc;
    item.prev_val = prev_v;
    item.cur_val  = cur_v;
    ap.write(item);
  end
endfunction : m_publish_change

// Advances n_cycles positive clock edges.
task std_uvm_probe::wait_clk(int unsigned n_cycles = 32'd1);
  repeat (n_cycles) begin
    m_wait_pos_clk();
  end
endtask : wait_clk

// Waits for active-low reset deassertion with optional cycle timeout.
task std_uvm_probe::wait_reset_done(int unsigned timeout_cycles = 32'd0);
  int unsigned waited = 32'd0;
  m_timed_out = 1'b0;
  while (is_in_reset()) begin
    if ((timeout_cycles > 32'd0) && (waited >= timeout_cycles)) begin
      m_timed_out = 1'b1;
      uvm_report_error("STD_UVM_PROBE",
        $sformatf("Probe '%s': timeout after %0d cycles waiting for reset deassertion",
          m_path, timeout_cycles),
        UVM_NONE);
      return;
    end
    m_wait_pos_clk();
    waited++;
  end
endtask : wait_reset_done

// Waits for the next synchronous transition event with zero idle polling.
task std_uvm_probe::wait_change(
  output T            new_val,
  input  int unsigned timeout_cycles = 32'd0
);
  m_timed_out = 1'b0;
  if (timeout_cycles == 32'd0) begin
    m_wait_change_ev();
    new_val = m_sampled_val;
    return;
  end

  begin
    bit got_change = 1'b0;
    fork
      begin
        fork
          begin
            m_wait_change_ev();
            got_change = 1'b1;
          end
          begin
            repeat (timeout_cycles) begin
              m_wait_pos_clk();
            end
          end
        join_any
        disable fork;
      end
    join
    new_val = got_change ? m_sampled_val : m_cur_val;
    if (!got_change) begin
      m_timed_out = 1'b1;
      uvm_report_error("STD_UVM_PROBE",
        $sformatf("Probe '%s': timeout after %0d cycles waiting for signal change (live=%s)",
          m_path, timeout_cycles, format_value()),
        UVM_NONE);
    end
  end
endtask : wait_change

// Races event-driven target matching against timeout_cycles clock edges.
task std_uvm_probe::m_wait_value_bounded(
  T            target,
  int unsigned timeout_cycles,
  output bit   matched
);
  bit got_match = 1'b0;
  fork
    begin
      fork
        begin
          while (m_in_rst || (m_sampled_val !== target)) begin
            m_wait_change_ev();
          end
          got_match = 1'b1;
        end
        begin
          repeat (timeout_cycles) begin
            m_wait_pos_clk();
            if (!m_in_rst && (m_cur_val === target)) begin
              got_match = 1'b1;
              break;
            end
          end
        end
      join_any
      disable fork;
    end
  join
  matched = got_match;
endtask : m_wait_value_bounded

// Waits until live/sampled signal equals target (four-state ===) out of reset.
task std_uvm_probe::wait_value(
  T            target,
  int unsigned timeout_cycles = 32'd0
);
  bit matched;
  m_timed_out = 1'b0;
  if (!m_in_rst && (m_cur_val === target)) begin
    return;
  end
  if (timeout_cycles == 32'd0) begin
    while (m_in_rst || (m_sampled_val !== target)) begin
      m_wait_change_ev();
    end
    return;
  end
  m_wait_value_bounded(target, timeout_cycles, matched);
  if (!matched) begin
    m_timed_out = 1'b1;
    uvm_report_error("STD_UVM_PROBE",
      $sformatf("Probe '%s': timeout after %0d cycles waiting for target value (live=%s)",
        m_path, timeout_cycles, format_value()),
      UVM_NONE);
  end
endtask : wait_value

`endif // STD_UVM_PROBE_SVH
