//------------------------------------------------------------------------------
//
// PACKAGE: uvm_pkg
//
// Minimal UVM base-class stubs providing enough surface for pattern catalog
// examples to parse and lint cleanly. API names follow UVM 1.2 / IEEE 1800.2.
//
//------------------------------------------------------------------------------

package uvm_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  // Enum: uvm_verbosity
  //
  // Standard UVM message verbosity levels.
  typedef enum int {
    UVM_NONE   = 0,
    UVM_LOW    = 100,
    UVM_MEDIUM = 200,
    UVM_HIGH   = 300
  } uvm_verbosity;

  // Enum: uvm_active_passive_enum
  //
  // Standard UVM agent operating mode selector.
  typedef enum bit {
    UVM_PASSIVE = 1'b0,
    UVM_ACTIVE  = 1'b1
  } uvm_active_passive_enum;

  typedef class uvm_component;

  //----------------------------------------------------------------------------
  // Class: uvm_phase
  //
  // Stub UVM execution phase handle.
  //----------------------------------------------------------------------------
  class uvm_phase;
  endclass : uvm_phase

  //----------------------------------------------------------------------------
  // Class: uvm_comparer
  //
  // Stub UVM object comparison policy handle.
  //----------------------------------------------------------------------------
  class uvm_comparer;
  endclass : uvm_comparer

  //----------------------------------------------------------------------------
  // Class: uvm_object
  //
  // Base class for data items, configuration objects, and sequences.
  //----------------------------------------------------------------------------
  class uvm_object;
    protected string m_name;

    // Function: new
    //
    // Constructs a named UVM object.
    function new(string name = "");
      m_name = name;
    endfunction : new

    // Function: get_name
    //
    // Returns the instance name of this object.
    virtual function string get_name();
      return m_name;
    endfunction : get_name

    // Function: do_copy
    //
    // Deep-copies fields from ~rhs~ into this object.
    virtual function void do_copy(uvm_object rhs);
    endfunction : do_copy

    // Function: do_compare
    //
    // Compares fields of this object against ~rhs~.
    virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
      return (rhs != null);
    endfunction : do_compare

    // Function: convert2string
    //
    // Returns a human-readable string representation of this object.
    virtual function string convert2string();
      return m_name;
    endfunction : convert2string
  endclass : uvm_object

  //----------------------------------------------------------------------------
  // Class: uvm_object_registry
  //
  // Stub factory type proxy for <uvm_object> derivatives.
  //----------------------------------------------------------------------------
  class uvm_object_registry #(type T = uvm_object);
    // Function: create
    //
    // Instantiates ~T~ via the stub factory proxy.
    static function T create(string name = "", uvm_component parent = null, string contxt = "");
      T obj = new(name);
      return obj;
    endfunction : create
  endclass : uvm_object_registry

  //----------------------------------------------------------------------------
  // Class: uvm_component
  //
  // Base class for hierarchical UVM testbench components.
  //----------------------------------------------------------------------------
  class uvm_component extends uvm_object;
    protected uvm_component m_parent;

    // Function: new
    //
    // Constructs a component with ~name~ under hierarchy ~parent~.
    function new(string name, uvm_component parent);
      super.new(name);
      m_parent = parent;
    endfunction : new

    // Function: get_parent
    //
    // Returns the parent component handle.
    virtual function uvm_component get_parent();
      return m_parent;
    endfunction : get_parent

    // Function: get_full_name
    //
    // Returns the dot-delimited hierarchical path of this component.
    virtual function string get_full_name();
      return (m_parent == null) ? m_name : {m_parent.get_full_name(), ".", m_name};
    endfunction : get_full_name

    // Function: build_phase
    //
    // UVM build phase callback.
    virtual function void build_phase(uvm_phase phase);
    endfunction : build_phase

    // Function: connect_phase
    //
    // UVM connect phase callback.
    virtual function void connect_phase(uvm_phase phase);
    endfunction : connect_phase

    // Function: end_of_elaboration_phase
    //
    // UVM end-of-elaboration phase callback.
    virtual function void end_of_elaboration_phase(uvm_phase phase);
    endfunction : end_of_elaboration_phase

    // Function: start_of_simulation_phase
    //
    // UVM start-of-simulation phase callback.
    virtual function void start_of_simulation_phase(uvm_phase phase);
    endfunction : start_of_simulation_phase

    // Function: check_phase
    //
    // UVM check phase callback.
    virtual function void check_phase(uvm_phase phase);
    endfunction : check_phase

    // Function: report_phase
    //
    // UVM report phase callback.
    virtual function void report_phase(uvm_phase phase);
    endfunction : report_phase

    // Task: run_phase
    //
    // UVM run phase callback.
    virtual task run_phase(uvm_phase phase);
    endtask : run_phase
  endclass : uvm_component

  //----------------------------------------------------------------------------
  // Class: uvm_component_registry
  //
  // Stub factory type proxy for <uvm_component> derivatives.
  //----------------------------------------------------------------------------
  class uvm_component_registry #(type T = uvm_component);
    // Function: create
    //
    // Instantiates ~T~ under ~parent~ via the stub factory proxy.
    static function T create(string name, uvm_component parent, string contxt = "");
      T obj = new(name, parent);
      return obj;
    endfunction : create
  endclass : uvm_component_registry

  //----------------------------------------------------------------------------
  // Class: uvm_config_db
  //
  // Stub typed configuration database.
  //----------------------------------------------------------------------------
  class uvm_config_db #(type T = int);
    static T m_store[string];

    // Function: set
    //
    // Stores ~value~ under ~inst_name~ and ~field_name~.
    static function void set(uvm_component cntxt, string inst_name, string field_name, T value);
      m_store[{inst_name, ".", field_name}] = value;
    endfunction : set

    // Function: get
    //
    // Looks up ~field_name~ for ~inst_name~, returning `1` on hit.
    static function bit get(uvm_component cntxt, string inst_name, string field_name, inout T value);
      string key = {inst_name, ".", field_name};
      if (m_store.exists(key) != 0) begin
        value = m_store[key];
        return 1'b1;
      end
      return 1'b0;
    endfunction : get
  endclass : uvm_config_db

  //----------------------------------------------------------------------------
  // Class: uvm_sequence_item
  //
  // Base class for protocol transaction items.
  //----------------------------------------------------------------------------
  class uvm_sequence_item extends uvm_object;
    // Function: new
    //
    // Constructs a named sequence item.
    function new(string name = "");
      super.new(name);
    endfunction : new
  endclass : uvm_sequence_item

  //----------------------------------------------------------------------------
  // Class: uvm_sequencer
  //
  // Base class for UVM transaction sequencers.
  //----------------------------------------------------------------------------
  class uvm_sequencer #(type REQ = uvm_sequence_item) extends uvm_component;
    // Function: new
    //
    // Constructs a sequencer under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
  endclass : uvm_sequencer

  //----------------------------------------------------------------------------
  // Class: uvm_driver
  //
  // Base class for UVM pin-level drivers.
  //----------------------------------------------------------------------------
  class uvm_driver #(type REQ = uvm_sequence_item) extends uvm_component;
    // Function: new
    //
    // Constructs a driver under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
  endclass : uvm_driver

  //----------------------------------------------------------------------------
  // Class: uvm_monitor
  //
  // Base class for passive UVM protocol monitors.
  //----------------------------------------------------------------------------
  class uvm_monitor extends uvm_component;
    // Function: new
    //
    // Constructs a monitor under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
  endclass : uvm_monitor

  //----------------------------------------------------------------------------
  // Class: uvm_agent
  //
  // Base class for UVM verification agents.
  //----------------------------------------------------------------------------
  class uvm_agent extends uvm_component;
    uvm_active_passive_enum is_active = UVM_ACTIVE;

    // Function: new
    //
    // Constructs an agent under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: get_is_active
    //
    // Returns whether this agent operates in `UVM_ACTIVE` or `UVM_PASSIVE` mode.
    virtual function uvm_active_passive_enum get_is_active();
      return is_active;
    endfunction : get_is_active
  endclass : uvm_agent

  //----------------------------------------------------------------------------
  // Class: uvm_env
  //
  // Base class for UVM verification environments.
  //----------------------------------------------------------------------------
  class uvm_env extends uvm_component;
    // Function: new
    //
    // Constructs an environment under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
  endclass : uvm_env

  //----------------------------------------------------------------------------
  // Class: uvm_test
  //
  // Base class for UVM tests.
  //----------------------------------------------------------------------------
  class uvm_test extends uvm_component;
    // Function: new
    //
    // Constructs a test under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new
  endclass : uvm_test

  //----------------------------------------------------------------------------
  // Class: uvm_sequence
  //
  // Base class for UVM stimulus sequences.
  //----------------------------------------------------------------------------
  class uvm_sequence #(type REQ = uvm_sequence_item) extends uvm_object;
    // Function: new
    //
    // Constructs a named sequence.
    function new(string name = "");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Main stimulus execution hook overridden by derived sequences.
    virtual task body();
    endtask : body
  endclass : uvm_sequence

  //----------------------------------------------------------------------------
  // Class: uvm_port_base
  //
  // Base class for stub UVM TLM ports and imps.
  //----------------------------------------------------------------------------
  class uvm_port_base;
  endclass : uvm_port_base

  //----------------------------------------------------------------------------
  // Class: uvm_analysis_port
  //
  // Stub UVM analysis broadcast port.
  //----------------------------------------------------------------------------
  class uvm_analysis_port #(type T = uvm_object) extends uvm_port_base;
    // Function: new
    //
    // Constructs an analysis port under ~parent~.
    function new(string name, uvm_component parent);
    endfunction : new

    // Function: write
    //
    // Broadcasts transaction ~t~ to connected subscribers.
    virtual function void write(T t);
    endfunction : write

    // Function: connect
    //
    // Connects this analysis port to ~provider~.
    virtual function void connect(uvm_port_base provider);
    endfunction : connect
  endclass : uvm_analysis_port

  //----------------------------------------------------------------------------
  // Class: uvm_analysis_imp
  //
  // Stub UVM analysis subscriber implementation port.
  //----------------------------------------------------------------------------
  class uvm_analysis_imp #(type T = uvm_object, type IMP = uvm_component) extends uvm_port_base;
    // Function: new
    //
    // Constructs an analysis imp bound to ~imp~.
    function new(string name, IMP imp);
    endfunction : new
  endclass : uvm_analysis_imp
endpackage : uvm_pkg
