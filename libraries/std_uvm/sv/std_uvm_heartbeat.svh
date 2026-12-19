//------------------------------------------------------------------------------
//
// CLASS: std_uvm_heartbeat
//
// Static heartbeat manager wrapping <uvm_heartbeat> with automatic run-phase
// window monitoring, +UVM_HEARTBEAT=<time> override, clean shutdown when
// traffic finishes, and diagnostic timeout reporting.
//
// CONTRACT
//   * [hb.config] configure(window, cntxt, comps, mode) registers monitored
//     components, heartbeat mode, and window on an underlying uvm_heartbeat.
//   * [hb.ping] ping(comp, desc) records component liveness and triggers the
//     heartbeat objection with zero per-component boilerplate.
//   * [hb.monitor] start_monitor spawns a window watchdog when window > 0 (or
//     overridden by +UVM_HEARTBEAT=<time>), terminates immediately on stop(),
//     and emits STD_HB_TIMEOUT fatal listing silent components and active
//     run-phase objections when a window expires without required activity.
//
// Example:
//| std_uvm_heartbeat::configure(200ns, this, '{env.mon});
//| std_uvm_heartbeat::ping(this, "axi beat");
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_HEARTBEAT_SVH
`define STD_UVM_HEARTBEAT_SVH

//------------------------------------------------------------------------------
// Class: std_uvm_heartbeat
//
// Static facade around <uvm_heartbeat> providing zero-boilerplate liveness
// pings and clean shutdown at end of traffic.
//------------------------------------------------------------------------------
class std_uvm_heartbeat;

  static protected uvm_heartbeat          m_hb;
  static protected uvm_callbacks_objection m_hb_obj;
  static protected uvm_event#(uvm_object) m_hb_ev;
  static protected uvm_component          m_cntxt;
  static protected uvm_component          m_comps[$];
  static protected uvm_component          m_window_pingers[$];
  static protected uvm_heartbeat_modes    m_mode        = UVM_ANY_ACTIVE;
  static protected time                   m_window      = 0;
  static protected time                   m_eff_window  = 0;
  static protected bit                    m_configured  = 1'b0;
  static protected bit                    m_running     = 1'b0;
  static protected longint unsigned       m_total_pings = 64'd0;
  static protected longint unsigned       m_win_pings   = 64'd0;

  // Function: configure
  //
  // Configures heartbeat monitoring over ~window~ (in 1ns package units) for
  // ~comps~ under ~cntxt~ using ~mode~.
  extern static function void configure(
    time                window,
    uvm_component       cntxt    = null,
    uvm_component       comps[$] = {},
    uvm_heartbeat_modes mode     = UVM_ANY_ACTIVE
  );

  // Function: ping
  //
  // Signals liveness activity from ~comp~ with optional description ~desc~.
  extern static function void ping(
    uvm_component comp,
    string        desc = ""
  );

  // Function: resolve_plusarg
  //
  // Queries ~+UVM_HEARTBEAT=<time>~ and returns the effective heartbeat window.
  extern static function time resolve_plusarg();

  // Task: start_monitor
  //
  // Spawns the non-blocking heartbeat watchdog loop in ~phase~ when the
  // effective heartbeat window is non-zero.
  extern static task start_monitor(
    uvm_phase     phase,
    uvm_component fallback_cntxt = null
  );

  // Function: stop
  //
  // Stops the active heartbeat watchdog immediately so simulation never hangs
  // waiting on the heartbeat timer after traffic completes.
  extern static function void stop();

  // Function: get_ping_count
  //
  // Returns the cumulative count of <ping> calls recorded during simulation.
  extern static function longint unsigned get_ping_count();

  // Function: get_window
  //
  // Returns the effective heartbeat window in 1ns package time units.
  extern static function time get_window();

  // Function: reset
  //
  // Stops monitoring and clears all static state and counters.
  extern static function void reset();

  extern static protected function void m_build_uvm_hb(uvm_component fallback_cntxt);
  extern static protected function bit m_has_pinged(uvm_component comp);
  extern static protected function bit m_window_ok();
  extern static protected function string m_format_silent();
  extern static protected function string m_format_objectors(uvm_phase phase);
  extern static protected task m_wait_window(
    time       win,
    output bit expired
  );
  extern static protected task m_watch_loop(
    uvm_phase phase,
    time      win
  );

endclass : std_uvm_heartbeat

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Instantiates the underlying uvm_heartbeat object and objection.
function void std_uvm_heartbeat::m_build_uvm_hb(uvm_component fallback_cntxt);
  uvm_component eff_cntxt;
  eff_cntxt = (m_cntxt != null) ? m_cntxt :
              ((fallback_cntxt != null) ? fallback_cntxt : uvm_root::get());
  m_cntxt  = eff_cntxt;
  m_hb_obj = new("std_uvm_heartbeat_obj");
  m_hb_ev  = new("std_uvm_heartbeat_ev");
  m_hb     = new("std_uvm_heartbeat", eff_cntxt, m_hb_obj);
  void'(m_hb.set_mode(m_mode));
  foreach (m_comps[i]) begin
    if (m_comps[i] != null) begin
      m_hb.add(m_comps[i]);
    end
  end
endfunction : m_build_uvm_hb

// Configures heartbeat parameters and constructs uvm_heartbeat state.
function void std_uvm_heartbeat::configure(
  time                window,
  uvm_component       cntxt    = null,
  uvm_component       comps[$] = {},
  uvm_heartbeat_modes mode     = UVM_ANY_ACTIVE
);
  stop();
  m_window     = window;
  m_eff_window = window;
  m_cntxt      = cntxt;
  m_mode       = mode;
  m_configured = 1'b1;
  m_comps.delete();
  foreach (comps[i]) begin
    if (comps[i] != null) begin
      m_comps.push_back(comps[i]);
    end
  end
  m_build_uvm_hb(cntxt);
endfunction : configure

// Returns 1 if comp already pinged during the current heartbeat window.
function bit std_uvm_heartbeat::m_has_pinged(uvm_component comp);
  foreach (m_window_pingers[i]) begin
    if (m_window_pingers[i] == comp) begin
      return 1'b1;
    end
  end
  return 1'b0;
endfunction : m_has_pinged

// Records liveness activity from comp and pulses m_hb_obj.
function void std_uvm_heartbeat::ping(
  uvm_component comp,
  string        desc = ""
);
  uvm_component eff_comp;
  string        eff_desc;

  eff_comp = (comp != null) ? comp :
             ((m_cntxt != null) ? m_cntxt : uvm_root::get());
  eff_desc = (desc != "") ? desc : "hb_ping";
  m_total_pings++;
  m_win_pings++;
  if (!m_has_pinged(eff_comp)) begin
    m_window_pingers.push_back(eff_comp);
  end
  if (m_hb_obj != null) begin
    m_hb_obj.raise_objection(eff_comp, eff_desc);
    m_hb_obj.drop_objection(eff_comp, eff_desc);
  end
endfunction : ping

// Resolves +UVM_HEARTBEAT=<time> against m_window.
function time std_uvm_heartbeat::resolve_plusarg();
  m_eff_window = std_uvm_plusarg::get_time("UVM_HEARTBEAT", m_window, "heartbeat window");
  return m_eff_window;
endfunction : resolve_plusarg

// Evaluates whether activity during the elapsed window satisfied m_mode.
function bit std_uvm_heartbeat::m_window_ok();
  int active_monitored = 0;
  if (m_comps.size() == 0) begin
    case (m_mode)
      UVM_NO_HB_MODE: return 1'b1;
      UVM_ONE_ACTIVE: return (m_window_pingers.size() == 1);
      UVM_ALL_ACTIVE,
      UVM_ANY_ACTIVE: return (m_win_pings > 64'd0);
      default:        return (m_win_pings > 64'd0);
    endcase
  end

  foreach (m_comps[i]) begin
    if (m_has_pinged(m_comps[i])) begin
      active_monitored++;
    end
  end
  case (m_mode)
    UVM_ALL_ACTIVE: return (active_monitored == m_comps.size());
    UVM_ANY_ACTIVE: return (active_monitored >= 1);
    UVM_ONE_ACTIVE: return (active_monitored == 1);
    UVM_NO_HB_MODE: return 1'b1;
    default:        return (active_monitored >= 1);
  endcase
endfunction : m_window_ok

// Formats silent monitored components for timeout diagnostics.
function string std_uvm_heartbeat::m_format_silent();
  string silent[$];
  if (m_comps.size() == 0) begin
    return "<all components silent>";
  end
  foreach (m_comps[i]) begin
    if (!m_has_pinged(m_comps[i])) begin
      silent.push_back(m_comps[i].get_full_name());
    end
  end
  if (silent.size() == 0) begin
    return "<none>";
  end
  return m_std_pa_join(silent, 0, silent.size() - 1, ", ");
endfunction : m_format_silent

// Formats active run-phase objections holding the phase open.
function string std_uvm_heartbeat::m_format_objectors(uvm_phase phase);
  uvm_objection phase_obj;
  uvm_object    objs[$];
  string        parts[$];

  if (phase == null) begin
    return "<none>";
  end
  phase_obj = phase.get_objection();
  if (phase_obj == null) begin
    return "<none>";
  end
  phase_obj.get_objectors(objs);
  if (objs.size() == 0) begin
    return "<none>";
  end
  foreach (objs[i]) begin
    string nm = (objs[i] != null) ? objs[i].get_full_name() : "<null>";
    if (nm == "") begin
      nm = (objs[i] != null) ? objs[i].get_name() : "<anon>";
    end
    parts.push_back($sformatf("%s(%0d)", nm, phase_obj.get_objection_count(objs[i])));
  end
  return m_std_pa_join(parts, 0, parts.size() - 1, ", ");
endfunction : m_format_objectors

// Waits for either window expiration or an explicit stop() request.
task std_uvm_heartbeat::m_wait_window(
  time       win,
  output bit expired
);
  bit win_expired = 1'b0;
  fork
    begin
      fork
        begin
          #(win);
          win_expired = 1'b1;
        end
        begin
          wait (!m_running);
        end
      join_any
      disable fork;
    end
  join
  expired = win_expired;
endtask : m_wait_window

// Runs periodic window checks until stop() or STD_HB_TIMEOUT fatal.
task std_uvm_heartbeat::m_watch_loop(
  uvm_phase phase,
  time      win
);
  while (m_running) begin
    bit expired;
    m_win_pings = 64'd0;
    m_window_pingers.delete();
    m_wait_window(win, expired);
    if (!m_running || !expired) begin
      break;
    end
    if (!m_window_ok()) begin
      string silent_s;
      string obj_s;
      silent_s = m_format_silent();
      obj_s    = m_format_objectors(phase);
      stop();
      uvm_report_fatal("STD_HB_TIMEOUT",
        $sformatf("No required heartbeat within %0dns (mode=%s). Silent=[%s] ActiveObjections=[%s]",
          longint'(win), m_mode.name(), silent_s, obj_s),
        UVM_NONE);
      return;
    end
    if (m_hb_ev != null) begin
      m_hb_ev.trigger();
    end
  end
endtask : m_watch_loop

// Starts background heartbeat monitoring in phase when effective window > 0.
task std_uvm_heartbeat::start_monitor(
  uvm_phase     phase,
  uvm_component fallback_cntxt = null
);
  time eff_win;
  stop();
  eff_win = resolve_plusarg();
  if (eff_win == 0) begin
    return;
  end
  if ((m_hb == null) || !m_configured) begin
    m_build_uvm_hb(fallback_cntxt);
  end
  if ((m_hb != null) && (m_comps.size() > 0)) begin
    m_hb.start(m_hb_ev);
    if (m_hb_ev != null) begin
      m_hb_ev.trigger();
    end
  end
  m_running = 1'b1;
  fork
    m_watch_loop(phase, eff_win);
  join_none
endtask : start_monitor

// Halts active heartbeat monitoring immediately.
function void std_uvm_heartbeat::stop();
  m_running = 1'b0;
  if (m_hb != null) begin
    m_hb.stop();
  end
endfunction : stop

// Returns total ping count across simulation.
function longint unsigned std_uvm_heartbeat::get_ping_count();
  return m_total_pings;
endfunction : get_ping_count

// Returns effective heartbeat window in 1ns units.
function time std_uvm_heartbeat::get_window();
  return m_eff_window;
endfunction : get_window

// Resets all static heartbeat configuration and counters.
function void std_uvm_heartbeat::reset();
  stop();
  m_hb          = null;
  m_hb_obj      = null;
  m_hb_ev       = null;
  m_cntxt       = null;
  m_mode        = UVM_ANY_ACTIVE;
  m_window      = 0;
  m_eff_window  = 0;
  m_configured  = 1'b0;
  m_total_pings = 64'd0;
  m_win_pings   = 64'd0;
  m_comps.delete();
  m_window_pingers.delete();
endfunction : reset

`endif // STD_UVM_HEARTBEAT_SVH
