//------------------------------------------------------------------------------
//
// CLASS: std_uvm_test
//
// Unparameterized abstract base <uvm_test> integrating <std_uvm_config> and
// <std_uvm_plusarg> startup audits, <std_uvm_heartbeat> watchdog management,
// `+UVM_SEQUENCE` execution via <std_uvm_sequence_runner>, drain-time setup, and
// JSON end-of-simulation reporting (`+SIM_SUMMARY`).
//
// CONTRACT
//   * [test.start_of_sim] start_of_simulation_phase runs
//     std_uvm_config::check_all_used, std_uvm_plusarg::check_unused, and
//     std_uvm_plusarg::report(UVM_LOW).
//   * [test.run] run_phase starts std_uvm_heartbeat monitoring if configured, resolves
//     +UVM_SEQUENCE (falling back to m_default_seq), raises run-phase
//     objection, applies drain time, runs std_uvm_sequence_runner::run, stops std_uvm_heartbeat,
//     and drops objection.
//   * [test.report] report_phase (and pre_abort on fatal exit) writes
//     sim_summary.json (configurable via +SIM_SUMMARY=<path>) with test name,
//     sequence spec, error/fatal/warning counts, sim time (ps & ns),
//     heartbeat pings, and PASS/FAIL status.
//
// Example:
//| class smoke_test extends std_uvm_test;
//|   `uvm_component_utils(smoke_test)
//|   function void end_of_elaboration_phase(uvm_phase phase);
//|     super.end_of_elaboration_phase(phase);
//|     set_default_sequencer(env.get_default_sequencer());
//|     set_default_sequence("smoke_vseq");
//|     set_heartbeat(200ns, '{env.mon});
//|   endfunction
//| endclass
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_TEST_SVH
`define STD_UVM_TEST_SVH

//------------------------------------------------------------------------------
// Class: std_uvm_test
//
// Abstract UVM test base wiring config/plusarg verification, heartbeat
// watchdog, sequence execution, and JSON run summaries.
//------------------------------------------------------------------------------
virtual class std_uvm_test extends uvm_test;

  `uvm_component_abstract_utils(std_uvm_test)

  protected uvm_sequencer_base m_default_sqr;
  protected string             m_default_seq     = "";
  protected string             m_active_seq_spec = "";
  protected string             m_summary_path    = "sim_summary.json";
  protected bit                m_auto_seq        = 1'b1;
  protected bit                m_strict_cfg      = 1'b1;
  protected bit                m_strict_plusargs = 1'b1;
  protected bit                m_summary_written = 1'b0;
  protected time               m_drain_time      = 0;
  protected uvm_phase          m_drain_phase;

  // Function: new
  //
  // Creates a test component named ~name~ under ~parent~.
  extern function new(string name = "std_uvm_test", uvm_component parent = null);

  // Function: set_default_sequencer
  //
  // Sets the default sequencer ~sqr~ used when launching `+UVM_SEQUENCE`.
  extern virtual function void set_default_sequencer(uvm_sequencer_base sqr);

  // Function: set_default_sequence
  //
  // Sets fallback sequence spec ~seq_spec~ used when `+UVM_SEQUENCE` is absent.
  extern virtual function void set_default_sequence(string seq_spec);

  // Function: set_heartbeat
  //
  // Configures <std_uvm_heartbeat> with ~window~, optional monitored ~comps~, and ~mode~.
  extern virtual function void set_heartbeat(
    time                window,
    uvm_component       comps[$] = {},
    uvm_heartbeat_modes mode     = UVM_ANY_ACTIVE
  );

  // Function: set_drain_time
  //
  // Configures post-objection drain time ~drain~ on ~phase~ (or ~run_phase~
  // when ~phase~ is ~null~).
  extern virtual function void set_drain_time(
    time      drain,
    uvm_phase phase = null
  );

  // Function: disable_auto_sequence
  //
  // Disables automatic `+UVM_SEQUENCE` execution in <run_phase> for tests with
  // custom procedural stimulus.
  extern virtual function void disable_auto_sequence();

  // Function: start_of_simulation_phase
  //
  // Audits unused config resources and plusargs, then prints the plusarg table.
  extern virtual function void start_of_simulation_phase(uvm_phase phase);

  // Task: run_phase
  //
  // Starts heartbeat monitoring, executes configured sequences under objection
  // with drain time, and stops heartbeat monitoring cleanly on completion.
  extern virtual task run_phase(uvm_phase phase);

  // Function: extract_phase
  //
  // Ensures heartbeat monitoring is stopped once ~run_phase~ finishes.
  extern virtual function void extract_phase(uvm_phase phase);

  // Function: report_phase
  //
  // Writes the JSON simulation summary file at end of simulation.
  extern virtual function void report_phase(uvm_phase phase);

  // Function: pre_abort
  //
  // Writes the JSON simulation summary file before early fatal termination.
  extern virtual function void pre_abort();

  extern protected function string m_json_escape(string s);
  extern protected function void m_write_sim_summary();

endclass : std_uvm_test

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Constructs std_uvm_test.
function std_uvm_test::new(string name = "std_uvm_test", uvm_component parent = null);
  super.new(name, parent);
endfunction : new

// Assigns default sequencer handle for automatic sequence execution.
function void std_uvm_test::set_default_sequencer(uvm_sequencer_base sqr);
  m_default_sqr = sqr;
endfunction : set_default_sequencer

// Assigns fallback sequence specification string.
function void std_uvm_test::set_default_sequence(string seq_spec);
  m_default_seq = seq_spec;
endfunction : set_default_sequence

// Configures std_uvm_heartbeat window, component list, and liveness mode.
function void std_uvm_test::set_heartbeat(
  time                window,
  uvm_component       comps[$] = {},
  uvm_heartbeat_modes mode     = UVM_ANY_ACTIVE
);
  std_uvm_heartbeat::configure(window, this, comps, mode);
endfunction : set_heartbeat

// Stores drain time and optional target phase.
function void std_uvm_test::set_drain_time(
  time      drain,
  uvm_phase phase = null
);
  m_drain_time  = drain;
  m_drain_phase = phase;
endfunction : set_drain_time

// Disables automatic run_phase sequence launching.
function void std_uvm_test::disable_auto_sequence();
  m_auto_seq = 1'b0;
endfunction : disable_auto_sequence

// Audits config_db and plusargs at start of simulation and prints report table.
function void std_uvm_test::start_of_simulation_phase(uvm_phase phase);
  super.start_of_simulation_phase(phase);
  if (m_auto_seq) begin
    m_active_seq_spec = std_uvm_plusarg::get_string("UVM_SEQUENCE", m_default_seq, "sequence spec");
  end
  m_summary_path = std_uvm_plusarg::get_string("SIM_SUMMARY", "sim_summary.json", "summary JSON path");
  void'(std_uvm_heartbeat::resolve_plusarg());
  void'(std_uvm_config::check_all_used(m_strict_cfg));
  void'(std_uvm_plusarg::check_unused(m_strict_plusargs));
  std_uvm_plusarg::report(UVM_LOW);
endfunction : start_of_simulation_phase

// Applies drain time, manages std_uvm_heartbeat, and executes +UVM_SEQUENCE on m_default_sqr.
task std_uvm_test::run_phase(uvm_phase phase);
  uvm_phase target_ph;

  super.run_phase(phase);
  target_ph = (m_drain_phase != null) ? m_drain_phase : phase;
  if ((m_drain_time > 0) && (target_ph != null) && (target_ph.get_objection() != null)) begin
    target_ph.get_objection().set_drain_time(this, m_drain_time);
  end

  std_uvm_heartbeat::start_monitor(phase, this);
  if (m_auto_seq) begin
    string seq_spec;
    seq_spec          = std_uvm_plusarg::get_string("UVM_SEQUENCE", m_default_seq, "sequence spec");
    m_active_seq_spec = seq_spec;
    if (seq_spec != "") begin
      phase.raise_objection(this, "UVM_SEQUENCE");
      std_uvm_sequence_runner::run(seq_spec, m_default_sqr, this);
      std_uvm_heartbeat::stop();
      phase.drop_objection(this, "UVM_SEQUENCE");
      return;
    end
  end
  if ((phase.get_objection() == null) ||
      (phase.get_objection().get_objection_total() == 0)) begin
    std_uvm_heartbeat::stop();
  end
endtask : run_phase

// Ensures heartbeat loop is stopped on entry to extract_phase.
function void std_uvm_test::extract_phase(uvm_phase phase);
  super.extract_phase(phase);
  std_uvm_heartbeat::stop();
endfunction : extract_phase

// Escapes backslashes and double quotes for JSON string values.
function string std_uvm_test::m_json_escape(string s);
  string parts[$];
  for (int i = 0; i < s.len(); i++) begin
    byte unsigned ch;
    ch = m_std_pa_char(s, i);
    if (ch == 8'h22) begin
      parts.push_back("\\\"");
    end else if (ch == 8'h5c) begin
      parts.push_back("\\\\");
    end else begin
      parts.push_back(s.substr(i, i));
    end
  end
  return m_std_pa_join(parts, 0, parts.size() - 1, "");
endfunction : m_json_escape

// Writes sim_summary.json once with status, counts, sim time, and hb pings.
function void std_uvm_test::m_write_sim_summary();
  uvm_coreservice_t cs;
  uvm_report_server srv;
  int               err_cnt;
  int               fat_cnt;
  int               warn_cnt;
  longint unsigned  time_ns;
  longint unsigned  time_ps;
  longint unsigned  hb_pings;
  string            status_s;
  string            test_nm;
  int               fd;

  if (m_summary_written || (m_summary_path == "")) begin
    return;
  end
  m_summary_written = 1'b1;

  cs       = uvm_coreservice_t::get();
  srv      = cs.get_report_server();
  err_cnt  = srv.get_severity_count(UVM_ERROR);
  fat_cnt  = srv.get_severity_count(UVM_FATAL);
  warn_cnt = srv.get_severity_count(UVM_WARNING);
  status_s = ((err_cnt == 0) && (fat_cnt == 0)) ? "PASS" : "FAIL";
  time_ns  = m_std_pa_u64_t'($time);
  time_ps  = m_std_pa_u64_t'($realtime * 1000.0);
  hb_pings = std_uvm_heartbeat::get_ping_count();
  test_nm  = get_type_name();
  if (test_nm == "") begin
    test_nm = get_name();
  end

  fd = $fopen(m_summary_path, "w");
  if (fd == 0) begin
    uvm_report_error("STD_SUMMARY",
      $sformatf("Failed to open summary file '%s' for writing", m_summary_path), UVM_NONE);
    return;
  end
  $fdisplay(fd, "{");
  $fdisplay(fd, "  \"test_name\": \"%s\",", m_json_escape(test_nm));
  $fdisplay(fd, "  \"sequence_spec\": \"%s\",", m_json_escape(m_active_seq_spec));
  $fdisplay(fd, "  \"uvm_errors\": %0d,", err_cnt);
  $fdisplay(fd, "  \"uvm_fatals\": %0d,", fat_cnt);
  $fdisplay(fd, "  \"uvm_warnings\": %0d,", warn_cnt);
  $fdisplay(fd, "  \"sim_time_ps\": %0d,", time_ps);
  $fdisplay(fd, "  \"sim_time_ns\": %0d,", time_ns);
  $fdisplay(fd, "  \"heartbeat_pings\": %0d,", hb_pings);
  $fdisplay(fd, "  \"status\": \"%s\"", status_s);
  $fdisplay(fd, "}");
  $fclose(fd);
endfunction : m_write_sim_summary

// Writes sim_summary.json during normal report_phase completion.
function void std_uvm_test::report_phase(uvm_phase phase);
  super.report_phase(phase);
  m_write_sim_summary();
endfunction : report_phase

// Writes sim_summary.json when simulation aborts early via UVM_FATAL.
function void std_uvm_test::pre_abort();
  super.pre_abort();
  std_uvm_heartbeat::stop();
  m_write_sim_summary();
endfunction : pre_abort

`endif // STD_UVM_TEST_SVH
