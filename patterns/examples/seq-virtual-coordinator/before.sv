`include "uvm_macros.svh"
import uvm_pkg::*;
// BEFORE: the cross-agent coordination lives in dma_test and in a DMA sequence that was handed
// the CPU agent's driver. Four reach-throughs are marked REACH 1 of 4 to REACH 4 of 4. What makes
// a monitor sample is not modelled on either side of this example; see README.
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
  bit [31:0] ctrl = 32'h0;   // this driver's shadow of the control register
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
endclass
class bus_monitor extends uvm_monitor;
  `uvm_component_utils(bus_monitor)
  bus_item last_item = null;   // what samples the pins is not modelled here. See README.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
endclass
class bus_agent extends uvm_agent;
  `uvm_component_utils(bus_agent)
  bus_sqr sqr; bus_driver drv; bus_monitor mon;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase); super.build_phase(phase);
    sqr = bus_sqr::type_id::create("sqr", this); mon = bus_monitor::type_id::create("mon", this);
    drv = bus_driver::type_id::create("drv", this);
  endfunction
endclass
class sys_env extends uvm_env;
  `uvm_component_utils(sys_env)
  bus_agent cpu_agt; bus_agent dma_agt;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase); super.build_phase(phase);
    cpu_agt = bus_agent::type_id::create("cpu_agt", this);
    dma_agt = bus_agent::type_id::create("dma_agt", this);
  endfunction
endclass
class dma_xfer_seq extends uvm_sequence#(bus_item);
  `uvm_object_utils(dma_xfer_seq)
  // REACH 1 of 4: a DMA sequence holding the CPU agent's driver, so it can re-arm the engine.
  bus_driver cpu_drv; bus_sqr sqr; int unsigned n_beats = 4;
  function new(string name = "dma_xfer_seq"); super.new(name); endfunction
  task body();
    bus_item it;
    for (int i = 0; i < n_beats; i++) begin
      it = bus_item::type_id::create("it"); it.addr = i;
      // REACH 2 of 4: the DMA sequence writes a field inside that other agent's driver.
      cpu_drv.ctrl = i; sqr.put(it); end
  endtask
endclass
class dma_test extends uvm_test;
  `uvm_component_utils(dma_test)
  sys_env env;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase); super.build_phase(phase);
    env = sys_env::type_id::create("env", this);
  endfunction
  task run_phase(uvm_phase phase);
    dma_xfer_seq s = dma_xfer_seq::type_id::create("s");
    // REACH 3 of 4: the test arms the engine by writing the CPU driver's register shadow itself.
    env.cpu_agt.drv.ctrl = 32'h1;
    // REACH 4 of 4: the test waits on a field inside the DMA agent's monitor, then hands the
    // sequence two handles it fetched from inside the environment.
    wait (env.dma_agt.mon.last_item != null);
    s.cpu_drv = env.cpu_agt.drv; s.sqr = env.dma_agt.sqr; s.body();
  endtask
endclass
