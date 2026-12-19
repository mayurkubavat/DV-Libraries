`include "uvm_macros.svh"
import uvm_pkg::*;
// BEFORE: the interface is parameterized, so the virtual interface type is too,
// so driver, agent and env all carry DW/AW and every instance is a distinct type.
interface bus_if #(parameter int DW = 32, parameter int AW = 16) (input logic clk);
  logic [AW-1:0] addr; logic [DW-1:0] wdata; logic valid;
endinterface
class bus_item extends uvm_sequence_item;
  `uvm_object_utils(bus_item)
  bit [63:0] addr; bit [63:0] data;        // widest possible, truncated at the pin
  function new(string name = "bus_item"); super.new(name); endfunction
endclass
class bus_driver #(int DW = 32, int AW = 16) extends uvm_driver#(bus_item);
  `uvm_component_param_utils(bus_driver#(DW, AW))
  virtual bus_if #(DW, AW) vif;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual bus_if #(DW, AW))::get(this, "", "vif", vif))
      `uvm_fatal("VIF", "no bus_if")
  endfunction
  task drive(bus_item it);
    @(posedge vif.clk); vif.addr <= it.addr[AW-1:0]; vif.wdata <= it.data[DW-1:0]; vif.valid <= 1;
  endtask
endclass
class bus_agent #(int DW = 32, int AW = 16) extends uvm_agent;
  `uvm_component_param_utils(bus_agent#(DW, AW))
  bus_driver #(DW, AW) drv;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    drv = bus_driver#(DW, AW)::type_id::create("drv", this);
  endfunction
endclass
class soc_env extends uvm_env;
  `uvm_component_utils(soc_env)
  bus_agent #(32, 16) cpu_agt;             // two widths: two unrelated agent types,
  bus_agent #(64, 40) dma_agt;             // no common base to hold them in an array
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    cpu_agt = bus_agent#(32, 16)::type_id::create("cpu_agt", this);
    dma_agt = bus_agent#(64, 40)::type_id::create("dma_agt", this);
  endfunction
endclass
