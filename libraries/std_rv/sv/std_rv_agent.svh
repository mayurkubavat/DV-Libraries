//------------------------------------------------------------------------------
//
// CLASS: std_rv_agent
//
// Standard parameterized UVM ready/valid agent assembling `m_mon`
// (<std_rv_monitor #(T)>), optional `m_seqr` (`uvm_sequencer #(std_rv_item #(T))`)
// and `m_src_drv` (<std_rv_source_driver #(T)>) in `STD_RV_SOURCE` mode, or
// optional `m_snk_drv` (<std_rv_sink_driver #(T)>) in `STD_RV_SINK` mode, and
// forwarding `m_mon.ap` through `ap`.
//
// CONTRACT
//   * [rv.agt_build] Always instantiates `m_mon` and pass-through `ap`. When
//     `m_cfg.is_active == UVM_ACTIVE` and `m_cfg.role == STD_RV_SOURCE`, builds
//     `m_seqr` and `m_src_drv`; when `m_cfg.is_active == UVM_ACTIVE` and
//     `m_cfg.role == STD_RV_SINK`, builds `m_snk_drv`.
//   * [rv.agt_connect] Connects `m_mon.ap` to `this.ap` in all roles and binds
//     `m_src_drv.seq_item_port` to `m_seqr.seq_item_export` in active source mode.
//
//------------------------------------------------------------------------------

`ifndef STD_RV_AGENT_SVH
`define STD_RV_AGENT_SVH

//------------------------------------------------------------------------------
// Class: std_rv_agent
//
// Parameterized ready/valid UVM agent supporting source, sink, and passive roles.
//------------------------------------------------------------------------------
class std_rv_agent #(type T = logic [31:0]) extends uvm_agent;

  `uvm_component_param_utils(std_rv_agent #(T))

  typedef std_rv_cfg #(T)                   cfg_t;
  typedef uvm_sequencer #(std_rv_item #(T)) seqr_t;
  typedef std_rv_monitor #(T)               mon_t;

  const static string type_name = "std_rv_agent";

  uvm_analysis_port #(std_rv_item #(T)) ap;
  uvm_sequencer #(std_rv_item #(T))     m_seqr;
  std_rv_source_driver #(T)             m_src_drv;
  std_rv_sink_driver #(T)               m_snk_drv;
  std_rv_monitor #(T)                   m_mon;

  protected std_rv_cfg #(T) m_cfg;

  // Function: new
  //
  // Creates a parameterized ready/valid agent component under ~parent~.
  function new(string name = "std_rv_agent", uvm_component parent = null);
    super.new(name, parent);
  endfunction : new

  // Function: get_type_name
  //
  // Returns the canonical class type name `"std_rv_agent"`.
  virtual function string get_type_name();
    return type_name;
  endfunction : get_type_name

  // Function: set_cfg
  //
  // Assigns configuration handle ~cfg~ directly prior to `build_phase`.
  virtual function void set_cfg(cfg_t cfg);
    m_cfg = cfg;
  endfunction : set_cfg

  // Function: get_cfg
  //
  // Returns the active <std_rv_cfg #(T)> handle governing this agent.
  extern virtual function cfg_t get_cfg();

  // Function: get_sequencer
  //
  // Returns `m_seqr` when configured as an active `STD_RV_SOURCE` (else `null`).
  extern virtual function seqr_t get_sequencer();

  // Function: get_monitor
  //
  // Returns this agent's <std_rv_monitor #(T)> instance `m_mon`.
  extern virtual function mon_t get_monitor();

  // Function: build_phase
  //
  // Resolves `cfg`, constructs `m_mon` and `ap`, and conditionally constructs
  // source or sink driver subcomponents.
  extern virtual function void build_phase(uvm_phase phase);

  // Function: connect_phase
  //
  // Wires `m_mon.ap` to `ap` and connects `m_src_drv` to `m_seqr` when present.
  extern virtual function void connect_phase(uvm_phase phase);

endclass : std_rv_agent

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Returns the agent configuration handle.
function std_rv_agent::cfg_t std_rv_agent::get_cfg();
  return m_cfg;
endfunction : get_cfg

// Returns the active source sequencer handle (or null).
function std_rv_agent::seqr_t std_rv_agent::get_sequencer();
  return m_seqr;
endfunction : get_sequencer

// Returns the passive monitor subcomponent handle.
function std_rv_agent::mon_t std_rv_agent::get_monitor();
  return m_mon;
endfunction : get_monitor

// Resolves configuration, propagates cfg to children, and builds subcomponents.
function void std_rv_agent::build_phase(uvm_phase phase);
  super.build_phase(phase);
  if (m_cfg == null) begin
    if (!uvm_config_db #(std_rv_cfg #(T))::get(this, "", STD_RV_CFG_FIELD, m_cfg)) begin
      uvm_report_fatal("STD_RV_CFG",
        $sformatf("[%s] Missing std_rv_cfg in uvm_config_db under field '%s'",
          get_full_name(), STD_RV_CFG_FIELD),
        UVM_NONE);
      return;
    end
  end
  if (m_cfg.vif == null) begin
    uvm_report_fatal("STD_RV_CFG",
      $sformatf("[%s] std_rv_cfg.vif is null", get_full_name()),
      UVM_NONE);
    return;
  end

  is_active = (m_cfg.role == STD_RV_PASSIVE) ? UVM_PASSIVE : m_cfg.is_active;
  ap        = new("ap", this);

  uvm_config_db #(std_rv_cfg #(T))::set(this, "*", STD_RV_CFG_FIELD, m_cfg);

  m_mon = std_rv_monitor#(T)::type_id::create("m_mon", this);
  if ((is_active == UVM_ACTIVE) && (m_cfg.role == STD_RV_SOURCE)) begin
    m_seqr    = uvm_sequencer#(std_rv_item#(T))::type_id::create("m_seqr", this);
    m_src_drv = std_rv_source_driver#(T)::type_id::create("m_src_drv", this);
  end else if ((is_active == UVM_ACTIVE) && (m_cfg.role == STD_RV_SINK)) begin
    m_snk_drv = std_rv_sink_driver#(T)::type_id::create("m_snk_drv", this);
  end
endfunction : build_phase

// Connects monitor ap pass-through and active source driver/sequencer TLM port.
function void std_rv_agent::connect_phase(uvm_phase phase);
  super.connect_phase(phase);
  m_mon.ap.connect(this.ap);
  if ((m_src_drv != null) && (m_seqr != null)) begin
    m_src_drv.seq_item_port.connect(m_seqr.seq_item_export);
  end
endfunction : connect_phase

`endif // STD_RV_AGENT_SVH
