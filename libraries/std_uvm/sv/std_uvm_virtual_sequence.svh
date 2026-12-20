//------------------------------------------------------------------------------
//
// CLASS: std_uvm_virtual_sequence
//
// Thin base virtual sequence extending <uvm_sequence #(uvm_sequence_item)>
// with factory registration and a <ping_heartbeat> convenience helper.
//
// CONTRACT
//   * [vseq.base] Registers std_uvm_virtual_sequence with uvm_object_utils and forwards
//     ping_heartbeat(desc) to std_uvm_heartbeat::ping using m_sequencer when available.
//
// Example:
//| class smoke_vseq extends std_uvm_virtual_sequence;
//|   `uvm_object_utils(smoke_vseq)
//|   virtual task body();
//|     ping_heartbeat("smoke start");
//|   endtask
//| endclass
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_VIRTUAL_SEQUENCE_SVH
`define STD_UVM_VIRTUAL_SEQUENCE_SVH

//------------------------------------------------------------------------------
// Class: std_uvm_virtual_sequence
//
// Base virtual sequence class for sequences launched via <std_uvm_sequence_runner>.
//------------------------------------------------------------------------------
class std_uvm_virtual_sequence extends uvm_sequence #(uvm_sequence_item);

  `uvm_object_utils(std_uvm_virtual_sequence)

  // Function: new
  //
  // Creates a new virtual sequence instance named ~name~.
  extern function new(string name = "std_uvm_virtual_sequence");

  // Function: ping_heartbeat
  //
  // Emits a heartbeat ping via <std_uvm_heartbeat::ping> associated with ~m_sequencer~
  // (or <uvm_root> when running without a sequencer).
  extern virtual function void ping_heartbeat(string desc = "");

endclass : std_uvm_virtual_sequence

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Constructs std_uvm_virtual_sequence.
function std_uvm_virtual_sequence::new(string name = "std_uvm_virtual_sequence");
  super.new(name);
endfunction : new

// Triggers heartbeat activity from this virtual sequence.
function void std_uvm_virtual_sequence::ping_heartbeat(string desc = "");
  uvm_component comp;
  comp = (m_sequencer != null) ? m_sequencer : uvm_root::get();
  std_uvm_heartbeat::ping(comp, desc);
endfunction : ping_heartbeat

`endif // STD_UVM_VIRTUAL_SEQUENCE_SVH
