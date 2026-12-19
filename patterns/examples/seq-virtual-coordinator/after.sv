`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: dma_vseq owns the coordination, sys_env wires it, dma_test starts it. KEY MOVE marks
// each step. bus_monitor.last_item is still here, and no class in this file reads it. See README.
class bus_item extends uvm_sequence_item;
  `uvm_object_utils(bus_item)
  bit [31:0] addr = 32'h0; bit [31:0] data = 32'h0;
  function new(string name = "bus_item"); super.new(name); endfunction
endclass
class bus_sqr extends uvm_sequencer#(bus_item);
  `uvm_component_utils(bus_sqr)
  bus_item q[$];   // the stub has no pull port, so put stands in for one. See README.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  task put(bus_item it); q.push_back(it); endtask
endclass
class bus_driver extends uvm_driver#(bus_item);
  `uvm_component_utils(bus_driver)
  bit [31:0] ctrl = 32'h0;   // the control-register shadow; no class outside this one writes it
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
endclass
class bus_monitor extends uvm_monitor;
  `uvm_component_utils(bus_monitor)
  bus_item last_item = null;   // the field before.sv reached for. No class here reads it.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
endclass
class bus_agent extends uvm_agent;
  `uvm_component_utils(bus_agent)
  bus_sqr sqr; bus_driver drv; bus_monitor mon;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase); super.build_phase(phase);
    sqr = bus_sqr::type_id::create("sqr", this); mon = bus_monitor::type_id::create("mon", this);
    drv = bus_driver::type_id::create("drv", this); endfunction
endclass
class cpu_reg_write_seq extends uvm_sequence#(bus_item);
  `uvm_object_utils(cpu_reg_write_seq)
  bit [31:0] data = 32'h1; bus_sqr sqr;   // KEY MOVE: one sequencer, its own, and no other agent
  function new(string name = "cpu_reg_write_seq"); super.new(name); endfunction
  task body(); bus_item it = bus_item::type_id::create("it"); it.data = data; sqr.put(it); endtask
endclass
class dma_transfer_seq extends uvm_sequence#(bus_item);
  `uvm_object_utils(dma_transfer_seq)
  int unsigned n_beats = 4; bus_sqr sqr;   // the other per-agent sequence, equally ignorant
  function new(string name = "dma_transfer_seq"); super.new(name); endfunction
  task body(); bus_item it;
    for (int i = 0; i < n_beats; i++) begin
      it = bus_item::type_id::create("it"); it.addr = i; sqr.put(it); end endtask
endclass
class dma_vseq extends uvm_sequence#(bus_item);
  `uvm_object_utils(dma_vseq)
  bus_sqr cpu_sqr; bus_sqr dma_sqr;   // KEY MOVE: one sequencer handle per agent, injected
  function new(string name = "dma_vseq"); super.new(name); endfunction
  // A bench where the engine must signal completion, rather than the register write simply
  // returning, adds an analysis-imp component in the env and waits on its flag here.
  task body(); cpu_reg_write_seq w = cpu_reg_write_seq::type_id::create("w");   // KEY MOVE: order
    dma_transfer_seq x = dma_transfer_seq::type_id::create("x");
    if (cpu_sqr == null || dma_sqr == null) `uvm_fatal("SQR", "vseq has no sequencer pair")
    w.sqr = cpu_sqr; w.body(); x.sqr = dma_sqr; x.body(); endtask
endclass
class sys_env extends uvm_env;
  `uvm_component_utils(sys_env)
  bus_agent cpu_agt; bus_agent dma_agt; dma_vseq vseq;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase); super.build_phase(phase);
    cpu_agt = bus_agent::type_id::create("cpu_agt", this);
    dma_agt = bus_agent::type_id::create("dma_agt", this);
    vseq = dma_vseq::type_id::create("vseq"); endfunction
  function void connect_phase(uvm_phase phase);   // KEY MOVE: the wiring step lives here
    vseq.cpu_sqr = cpu_agt.sqr; vseq.dma_sqr = dma_agt.sqr;
  endfunction
endclass
class dma_test extends uvm_test;
  `uvm_component_utils(dma_test)
  sys_env env;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase); super.build_phase(phase);
    env = sys_env::type_id::create("env", this); endfunction
  task run_phase(uvm_phase phase); env.vseq.body(); endtask   // KEY MOVE: one virtual sequence
endclass
