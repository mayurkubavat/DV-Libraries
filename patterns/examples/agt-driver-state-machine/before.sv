//------------------------------------------------------------------------------
//
// FILE: before.sv
//
// Driver as Protocol State Machine (agt-driver-state-machine) — Intentional BEFORE smell baseline documented with UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
// BEFORE: the whole link protocol is one case statement inside one run_phase.
// The smallest unit a user can replace is the driver class, so a variant that
// wants a different response phase copies the loop and everything around it.
typedef enum {IDLE, ADDR, DATA, RESP} link_state_e;
//----------------------------------------------------------------------------
// Class: link_item
//
// Anti-pattern baseline class `link_item` for Driver as Protocol State Machine (agt-driver-state-machine).
//----------------------------------------------------------------------------
class link_item extends uvm_sequence_item;
  `uvm_object_utils(link_item)
  bit [7:0] addr; bit [7:0] data; bit [1:0] resp;
  // Function: new
  //
  // Constructs `link_item`.
  function new(string name = "link_item"); super.new(name); endfunction
endclass
//----------------------------------------------------------------------------
// Class: link_driver
//
// Anti-pattern baseline class `link_driver` for Driver as Protocol State Machine (agt-driver-state-machine).
//----------------------------------------------------------------------------
class link_driver extends uvm_driver#(link_item);
  `uvm_component_utils(link_driver)
  link_state_e state = IDLE;
  int unsigned beat;
  bit [1:0] resp_in = 2'b00;                     // what the slave returned
  // Function: new
  //
  // Constructs `link_driver`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  // Task: run_phase
  //
  // SMELL: every state of the protocol is a case arm. No state has a name a
  // user can reach, so the only override surface is the whole class.
  task run_phase(uvm_phase phase);
    link_item it = link_item::type_id::create("it");
    forever begin
      case (state)
        IDLE: begin #10; beat = 0; state = ADDR; end
        ADDR: begin #10; it.addr = 8'hA0; state = DATA; end
        DATA: begin
          #10; it.data = it.data + 8'(beat); beat++;
          if (beat == 4) state = RESP;
        end
        RESP: begin
          #10; it.resp = resp_in;                // the variant changes this
          if (it.resp != 2'b00)
            `uvm_error("LNK", "slave returned an error response")   // and this
          state = IDLE;
        end
        default: state = IDLE;
      endcase
    end
  endtask
endclass
//----------------------------------------------------------------------------
// Class: link_driver_bad_resp
//
// SMELL: to change those two lines the variant owns a copy of all twenty.
// The copied body below differs from its parent's only in the RESP arm.
//----------------------------------------------------------------------------
class link_driver_bad_resp extends link_driver;
  `uvm_component_utils(link_driver_bad_resp)
  // Function: new
  //
  // Constructs `link_driver_bad_resp`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  task run_phase(uvm_phase phase);
    link_item it = link_item::type_id::create("it");
    forever begin
      case (state)
        IDLE: begin #10; beat = 0; state = ADDR; end
        ADDR: begin #10; it.addr = 8'hA0; state = DATA; end
        DATA: begin
          #10; it.data = it.data + 8'(beat); beat++;
          if (beat == 4) state = RESP;
        end
        RESP: begin
          #10; it.resp = 2'b11;                  // the whole point of the copy
          if (it.resp != 2'b00)
            `uvm_info("LNK", "injected an error response", UVM_LOW)
          state = IDLE;
        end
        default: state = IDLE;
      endcase
    end
  endtask
endclass
// A second variant, say one that stretches the DATA phase, copies the loop a
// third time. Every fix to the shared part is then three edits, and the
// compiler cannot tell anyone that two of them were missed.
