//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Driver as Protocol State Machine (agt-driver-state-machine) — Recommended AFTER implementation demonstrating UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: one class per protocol state; the loop runs the current one and asks it for the next.
class link_item extends uvm_sequence_item;
  `uvm_object_utils(link_item)
  bit [7:0] addr; bit [7:0] data; bit [1:0] resp;
  // Function: new
  //
  // Constructs `link_item`.
  function new(string name = "link_item"); super.new(name); endfunction : new
endclass : link_item
typedef class link_driver;
// KEY MOVE: the extension point is this abstract base, not the driver class.
virtual class link_state extends uvm_object;
  // Function: new
  //
  // Constructs `link_state`.
  function new(string name = "link_state"); super.new(name); endfunction : new
  // Task: run
  //
  // Executes `run`.
  pure virtual task run(link_driver drv, link_item it);
  // Function: next
  //
  // Executes `next`.
  pure virtual function link_state next(link_driver drv);
endclass : link_state
//----------------------------------------------------------------------------
// Class: idle_state
//
// Driver as Protocol State Machine (agt-driver-state-machine) reference class `idle_state`.
//----------------------------------------------------------------------------
class idle_state extends link_state;
  `uvm_object_utils(idle_state)
  // Function: new
  //
  // Constructs `idle_state`.
  function new(string name = "idle_state"); super.new(name); endfunction : new
  // Task: run
  //
  // Executes `run`.
  task run(link_driver drv, link_item it); #10; drv.beat = 0; endtask : run
  // Function: next
  //
  // Executes `next`.
  function link_state next(link_driver drv); return drv.states["ADDR"]; endfunction : next
endclass : idle_state
//----------------------------------------------------------------------------
// Class: addr_state
//
// Driver as Protocol State Machine (agt-driver-state-machine) reference class `addr_state`.
//----------------------------------------------------------------------------
class addr_state extends link_state;
  `uvm_object_utils(addr_state)
  // Function: new
  //
  // Constructs `addr_state`.
  function new(string name = "addr_state"); super.new(name); endfunction : new
  // Task: run
  //
  // Executes `run`.
  task run(link_driver drv, link_item it); #10; it.addr = 8'hA0; endtask : run
  // Function: next
  //
  // Executes `next`.
  function link_state next(link_driver drv); return drv.states["DATA"]; endfunction : next
endclass : addr_state
//----------------------------------------------------------------------------
// Class: data_state
//
// Driver as Protocol State Machine (agt-driver-state-machine) reference class `data_state`.
//----------------------------------------------------------------------------
class data_state extends link_state;
  `uvm_object_utils(data_state)
  // Function: new
  //
  // Constructs `data_state`.
  function new(string name = "data_state"); super.new(name); endfunction : new
  // Task: run
  //
  // Executes `run`.
  task run(link_driver drv, link_item it);
    while (drv.beat < 4) begin #10; it.data = it.data + 8'(drv.beat); drv.beat++; end
  endtask
  // Function: next
  //
  // Executes `next`.
  function link_state next(link_driver drv); return drv.states["RESP"]; endfunction : next
endclass : data_state
//----------------------------------------------------------------------------
// Class: resp_state
//
// Driver as Protocol State Machine (agt-driver-state-machine) reference class `resp_state`.
//----------------------------------------------------------------------------
class resp_state extends link_state;
  `uvm_object_utils(resp_state)
  // Function: new
  //
  // Constructs `resp_state`.
  function new(string name = "resp_state"); super.new(name); endfunction : new
  // Task: run
  //
  // Executes `run`.
  task run(link_driver drv, link_item it);
    #10; it.resp = drv.resp_in; if (it.resp != 2'b00) `uvm_error("LNK", "error response")
  endtask
  // Function: next
  //
  // Executes `next`.
  function link_state next(link_driver drv); return drv.states["IDLE"]; endfunction : next
endclass : resp_state
//----------------------------------------------------------------------------
// Class: link_driver
//
// Driver as Protocol State Machine (agt-driver-state-machine) reference class `link_driver`.
//----------------------------------------------------------------------------
class link_driver extends uvm_driver#(link_item);
  `uvm_component_utils(link_driver)
  link_state states[string]; int unsigned beat; bit [1:0] resp_in = 2'b00;  // shared context
  // Function: new
  //
  // Constructs `link_driver`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    states["IDLE"] = idle_state::type_id::create(); states["ADDR"] = addr_state::type_id::create();
    states["DATA"] = data_state::type_id::create(); states["RESP"] = resp_state::type_id::create();
  endfunction
  // KEY MOVE: the loop holds no case statement and names one state, the one it starts in.
  task run_phase(uvm_phase phase);
    link_item it = link_item::type_id::create("it"); link_state st = states["IDLE"];
    forever begin
      st.run(this, it); st = st.next(this);
    end
  endtask
endclass : link_driver
// KEY MOVE: the variant overrides one state class. link_driver is not subclassed.
class bad_resp_state extends resp_state;
  `uvm_object_utils(bad_resp_state)
  // Function: new
  //
  // Constructs `bad_resp_state`.
  function new(string name = "bad_resp_state"); super.new(name); endfunction : new
  // Task: run
  //
  // Executes `run`.
  task run(link_driver drv, link_item it); #10; it.resp = 2'b11; endtask : run
endclass : bad_resp_state
//----------------------------------------------------------------------------
// Class: link_test
//
// Driver as Protocol State Machine (agt-driver-state-machine) reference class `link_test`.
//----------------------------------------------------------------------------
class link_test extends uvm_test;
  `uvm_component_utils(link_test)
  link_driver drv;
  // Function: new
  //
  // Constructs `link_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase); drv = link_driver::type_id::create("drv", this);
  endfunction
  // Function: end_of_elaboration_phase
  //
  // UVM `end_of_elaboration_phase` hook.
  function void end_of_elaboration_phase(uvm_phase phase);
    drv.states["RESP"] = bad_resp_state::type_id::create();
  endfunction
endclass : link_test
// Real UVM writes the swap above as set_type_override_by_type(resp_state::get_type(),
// bad_resp_state::get_type()). The stub has no override API and its get_type() returns null.
