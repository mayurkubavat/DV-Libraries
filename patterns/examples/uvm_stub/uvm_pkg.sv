// Minimal UVM stubs: enough surface for catalog examples to parse and lint.
// Not a UVM implementation. API names follow UVM 1.2 / IEEE 1800.2.
package uvm_pkg;
  typedef enum {UVM_NONE, UVM_LOW, UVM_MEDIUM, UVM_HIGH} uvm_verbosity;
  typedef enum {UVM_PASSIVE, UVM_ACTIVE} uvm_active_passive_enum;

  typedef class uvm_component;

  class uvm_phase; endclass

  class uvm_object;
    protected string m_name;
    function new(string name = "");  m_name = name; endfunction
    virtual function string get_name(); return m_name; endfunction
  endclass

  class uvm_object_registry #(type T = uvm_object);
    static function T create(string name = "", uvm_component parent = null, string contxt = "");
      T obj = new(name); return obj;
    endfunction
  endclass

  class uvm_component extends uvm_object;
    protected uvm_component m_parent;
    function new(string name, uvm_component parent);
      super.new(name); m_parent = parent;
    endfunction
    virtual function uvm_component get_parent(); return m_parent; endfunction
    virtual function string get_full_name();
      return (m_parent == null) ? m_name : {m_parent.get_full_name(), ".", m_name};
    endfunction
    virtual function void build_phase(uvm_phase phase); endfunction
    virtual function void connect_phase(uvm_phase phase); endfunction
    virtual function void end_of_elaboration_phase(uvm_phase phase); endfunction
    virtual function void start_of_simulation_phase(uvm_phase phase); endfunction
    virtual function void check_phase(uvm_phase phase); endfunction
    virtual function void report_phase(uvm_phase phase); endfunction
    virtual task run_phase(uvm_phase phase); endtask
  endclass

  class uvm_component_registry #(type T = uvm_component);
    static function T create(string name, uvm_component parent, string contxt = "");
      T obj = new(name, parent); return obj;
    endfunction
  endclass

  class uvm_config_db #(type T = int);
    static T m_store[string];
    static function void set(uvm_component cntxt, string inst_name, string field_name, T value);
      m_store[{inst_name, ".", field_name}] = value;
    endfunction
    static function bit get(uvm_component cntxt, string inst_name, string field_name, inout T value);
      string key = {inst_name, ".", field_name};
      if (m_store.exists(key) != 0) begin value = m_store[key]; return 1; end
      return 0;
    endfunction
  endclass

  class uvm_sequence_item extends uvm_object;
    function new(string name = ""); super.new(name); endfunction
  endclass

  class uvm_sequencer #(type REQ = uvm_sequence_item) extends uvm_component;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
  endclass

  class uvm_driver #(type REQ = uvm_sequence_item) extends uvm_component;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
  endclass

  class uvm_monitor extends uvm_component;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
  endclass

  class uvm_agent extends uvm_component;
    uvm_active_passive_enum is_active = UVM_ACTIVE;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
  endclass

  class uvm_env extends uvm_component;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
  endclass

  class uvm_test extends uvm_component;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
  endclass

  class uvm_sequence #(type REQ = uvm_sequence_item) extends uvm_object;
    function new(string name = ""); super.new(name); endfunction
    virtual task body(); endtask
  endclass

  class uvm_port_base; endclass

  class uvm_analysis_port #(type T = uvm_object) extends uvm_port_base;
    function new(string name, uvm_component parent); endfunction
    virtual function void write(T t); endfunction
    virtual function void connect(uvm_port_base provider); endfunction
  endclass

  class uvm_analysis_imp #(type T = uvm_object, type IMP = uvm_component) extends uvm_port_base;
    function new(string name, IMP imp); endfunction
  endclass
endpackage
