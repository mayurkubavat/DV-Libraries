//------------------------------------------------------------------------------
//
// CLASS: std_uvm_env
//
// Unparameterized abstract base <uvm_env> providing standard virtual sequencer
// storage (~m_vsqr~) and <get_default_sequencer> discovery for <std_uvm_test>.
//
// CONTRACT
//   * [env.base] Unparameterized virtual class registered via
//     uvm_component_abstract_utils(std_uvm_env), exposing m_vsqr via
//     get_default_sequencer().
//
// Example:
//| class chip_env extends std_uvm_env;
//|   `uvm_component_utils(chip_env)
//| endclass
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_ENV_SVH
`define STD_UVM_ENV_SVH

//------------------------------------------------------------------------------
// Class: std_uvm_env
//
// Abstract base UVM environment with optional virtual sequencer handle.
//------------------------------------------------------------------------------
virtual class std_uvm_env extends uvm_env;

  `uvm_component_abstract_utils(std_uvm_env)

  protected uvm_sequencer #(uvm_sequence_item) m_vsqr;

  // Function: new
  //
  // Creates an environment component named ~name~ under ~parent~.
  extern function new(string name = "std_uvm_env", uvm_component parent = null);

  // Function: get_default_sequencer
  //
  // Returns the environment's default virtual sequencer ~m_vsqr~ (or ~null~
  // when unused).
  extern virtual function uvm_sequencer_base get_default_sequencer();

endclass : std_uvm_env

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Constructs std_uvm_env.
function std_uvm_env::new(string name = "std_uvm_env", uvm_component parent = null);
  super.new(name, parent);
endfunction : new

// Returns m_vsqr as uvm_sequencer_base.
function uvm_sequencer_base std_uvm_env::get_default_sequencer();
  return m_vsqr;
endfunction : get_default_sequencer

`endif // STD_UVM_ENV_SVH
