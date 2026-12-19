//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Abstract BFM Boundary (cfg-abstract-bfm) — Recommended AFTER implementation demonstrating UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: an abstract BFM class is the contract. The concrete, parameterized BFM
// is declared inside the interface, next to the pins. Driver, agent and env are
// unparameterized and all agents share one type.
class bus_item extends uvm_sequence_item;
  `uvm_object_utils(bus_item)
  bit [63:0] addr; bit [63:0] data;
  // Function: new
  //
  // Constructs `bus_item`.
  function new(string name = "bus_item"); super.new(name); endfunction : new
endclass : bus_item
//----------------------------------------------------------------------------
// Class: bus_bfm
//
// Abstract BFM Boundary (cfg-abstract-bfm) reference class `bus_bfm`.
//----------------------------------------------------------------------------
virtual class bus_bfm extends uvm_object;                // the contract
  // Function: new
  //
  // Constructs `bus_bfm`.
  function new(string name = "bus_bfm"); super.new(name); endfunction : new
  // Task: drive
  //
  // Executes `drive`.
  pure virtual task drive(bus_item it);
  // Function: data_width
  //
  // Executes `data_width`.
  pure virtual function int data_width();
endclass : bus_bfm
//----------------------------------------------------------------------------
// Interface: bus_if
//
// Abstract BFM Boundary (cfg-abstract-bfm) interface `bus_if`.
//----------------------------------------------------------------------------
interface bus_if #(parameter int DW = 32, parameter int AW = 16) (input logic clk);
  logic [AW-1:0] addr; logic [DW-1:0] wdata; logic valid;
  //----------------------------------------------------------------------------
  // Class: bfm_impl
  //
  // Abstract BFM Boundary (cfg-abstract-bfm) reference class `bfm_impl`.
  //----------------------------------------------------------------------------
  class bfm_impl extends bus_bfm;                        // parameters captured here
    // Function: new
    //
    // Constructs `bfm_impl`.
    function new(string name = "bfm_impl"); super.new(name); endfunction : new
    // Task: drive
    //
    // Executes `drive`.
    task drive(bus_item it);
      @(posedge clk); addr <= it.addr[AW-1:0]; wdata <= it.data[DW-1:0]; valid <= 1;
    endtask
    // Function: data_width
    //
    // Executes `data_width`.
    function int data_width(); return DW; endfunction : data_width
  endclass : bfm_impl
  bfm_impl bfm = new();
endinterface : bus_if
//----------------------------------------------------------------------------
// Class: bus_driver
//
// Abstract BFM Boundary (cfg-abstract-bfm) reference class `bus_driver`.
//----------------------------------------------------------------------------
class bus_driver extends uvm_driver#(bus_item);
  `uvm_component_utils(bus_driver)
  bus_bfm bfm;                                           // injected, abstract, unparameterized
  // Function: new
  //
  // Constructs `bus_driver`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (bfm == null) `uvm_fatal("WIRE", {get_full_name(), ": bfm not injected"})
  endfunction
  // Task: drive
  //
  // Executes `drive`.
  task drive(bus_item it); bfm.drive(it); endtask : drive
endclass : bus_driver
//----------------------------------------------------------------------------
// Class: bus_agent
//
// Abstract BFM Boundary (cfg-abstract-bfm) reference class `bus_agent`.
//----------------------------------------------------------------------------
class bus_agent extends uvm_agent;
  `uvm_component_utils(bus_agent)
  bus_bfm bfm; bus_driver drv;
  // Function: new
  //
  // Constructs `bus_agent`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (bfm == null) `uvm_fatal("WIRE", {get_full_name(), ": bfm not injected"})
    drv = bus_driver::type_id::create("drv", this);
    drv.bfm = bfm;
  endfunction
endclass : bus_agent
//----------------------------------------------------------------------------
// Class: soc_env
//
// Abstract BFM Boundary (cfg-abstract-bfm) reference class `soc_env`.
//----------------------------------------------------------------------------
class soc_env extends uvm_env;
  `uvm_component_utils(soc_env)
  bus_agent agts[string];                                // one type, any width
  // Function: new
  //
  // Constructs `soc_env`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    bus_bfm bfm;
    super.build_phase(phase);
    if (!uvm_config_db#(bus_bfm)::get(this, "", "cpu_bfm", bfm))
      `uvm_fatal("CFG", "soc_env found no bus_bfm published as cpu_bfm")
    agts["cpu"] = bus_agent::type_id::create("cpu_agt", this); agts["cpu"].bfm = bfm;
    if (!uvm_config_db#(bus_bfm)::get(this, "", "dma_bfm", bfm))
      `uvm_fatal("CFG", "soc_env found no bus_bfm published as dma_bfm")
    agts["dma"] = bus_agent::type_id::create("dma_agt", this); agts["dma"].bfm = bfm;
  endfunction
endclass : soc_env
