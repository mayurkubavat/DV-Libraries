//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Abstract BFM Boundary (cfg-abstract-bfm) — AFTER example.
// An unparameterized abstract <bus_bfm> class is the HVL contract while the
// concrete parameterized <bfm_impl> lives inside <bus_if>, keeping driver,
// agent, and environment completely unparameterized.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: cfg_abstract_bfm_base_pkg
//
// Unparameterized bus item and abstract BFM contract shared by <bus_if> and
// <cfg_abstract_bfm_pkg>.
//------------------------------------------------------------------------------
package cfg_abstract_bfm_base_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: bus_item
  //
  // Max-width bus transaction carrying 64-bit `addr` and `data`.
  //----------------------------------------------------------------------------
  class bus_item extends uvm_sequence_item;
    `uvm_object_utils(bus_item)

    bit [63:0] addr = 64'h0;
    bit [63:0] data = 64'h0;

    // Function: new
    //
    // Constructs a `bus_item`.
    function new(string name = "bus_item");
      super.new(name);
    endfunction : new

    // Function: do_copy
    //
    // Copies `addr` and `data` from ~rhs~.
    virtual function void do_copy(uvm_object rhs);
      bus_item rhs_t;
      super.do_copy(rhs);
      if ($cast(rhs_t, rhs)) begin
        addr = rhs_t.addr;
        data = rhs_t.data;
      end
    endfunction : do_copy

    // Function: do_compare
    //
    // Compares `addr` and `data` against ~rhs~.
    virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
      bus_item rhs_t;
      if (!$cast(rhs_t, rhs)) begin
        return 1'b0;
      end
      return super.do_compare(rhs, comparer) &&
             (addr == rhs_t.addr) && (data == rhs_t.data);
    endfunction : do_compare

    // Function: convert2string
    //
    // Formats `addr` and `data` for diagnostic logs.
    virtual function string convert2string();
      return $sformatf("addr=0x%016h data=0x%016h", addr, data);
    endfunction : convert2string
  endclass : bus_item

  //----------------------------------------------------------------------------
  // Class: bus_bfm
  //
  // Unparameterized abstract BFM contract hiding pin-width parameters.
  //----------------------------------------------------------------------------
  virtual class bus_bfm extends uvm_object;
    // Function: new
    //
    // Constructs a `bus_bfm` proxy handle.
    function new(string name = "bus_bfm");
      super.new(name);
    endfunction : new

    // Task: drive
    //
    // Drives ~it~ onto the concrete pin interface.
    pure virtual task drive(bus_item it);

    // Function: data_width
    //
    // Returns the active hardware data width of the concrete interface.
    pure virtual function int data_width();
  endclass : bus_bfm
endpackage : cfg_abstract_bfm_base_pkg

//------------------------------------------------------------------------------
// Interface: bus_if
//
// Parameterized plain-signal bus interface hosting concrete <bfm_impl>
// (no clocking blocks, no modports).
//------------------------------------------------------------------------------
interface bus_if #(
  parameter int DW = 32,
  parameter int AW = 16
) (
  input logic clk
);
  timeunit 1ns;
  timeprecision 1ps;

  import cfg_abstract_bfm_base_pkg::*;

  logic [AW-1:0] addr;
  logic [DW-1:0] wdata;
  logic          valid;

  //----------------------------------------------------------------------------
  // Class: bfm_impl
  //
  // Concrete BFM capturing `DW` and `AW` inside <bus_if>.
  //----------------------------------------------------------------------------
  class bfm_impl extends bus_bfm;
    // Function: new
    //
    // Constructs `bfm_impl`.
    function new(string name = "bfm_impl");
      super.new(name);
    endfunction : new

    // Task: drive
    //
    // Drives sliced address and write data onto interface pins on `posedge clk`.
    virtual task drive(bus_item it);
      @(posedge clk);
      addr  <= it.addr[AW-1:0];
      wdata <= it.data[DW-1:0];
      valid <= 1'b1;
    endtask : drive

    // Function: data_width
    //
    // Returns interface parameter `DW`.
    virtual function int data_width();
      return DW;
    endfunction : data_width
  endclass : bfm_impl

  bfm_impl bfm = new();
endinterface : bus_if

//------------------------------------------------------------------------------
// Package: cfg_abstract_bfm_pkg
//
// Unparameterized driver, agent, and SoC environment consuming <bus_bfm>.
//------------------------------------------------------------------------------
package cfg_abstract_bfm_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import cfg_abstract_bfm_base_pkg::*;

  // Enum: soc_port_e
  //
  // Port index enum keying heterogeneous agents in <soc_env>.
  typedef enum bit {
    SOC_PORT_CPU = 1'b0,
    SOC_PORT_DMA = 1'b1
  } soc_port_e;

  //----------------------------------------------------------------------------
  // Class: bus_driver
  //
  // Unparameterized driver receiving an injected abstract <bus_bfm> handle.
  //----------------------------------------------------------------------------
  class bus_driver extends uvm_driver#(bus_item);
    `uvm_component_utils(bus_driver)

    bus_bfm bfm = null;

    // Function: new
    //
    // Constructs `bus_driver` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Fails fast if `bfm` was not injected prior to build.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (bfm == null) begin
        `uvm_fatal("WIRE", {get_full_name(), ": bfm not injected"})
      end
    endfunction : build_phase

    // Task: drive
    //
    // Delegates pin driving to the abstract `bfm`.
    virtual task drive(bus_item it);
      bfm.drive(it);
    endtask : drive
  endclass : bus_driver

  //----------------------------------------------------------------------------
  // Class: bus_agent
  //
  // Unparameterized agent forwarding `bfm` to `drv` when `UVM_ACTIVE`.
  //----------------------------------------------------------------------------
  class bus_agent extends uvm_agent;
    `uvm_component_utils(bus_agent)

    bus_bfm    bfm = null;
    bus_driver drv;

    // Function: new
    //
    // Constructs `bus_agent` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Validates `bfm` and builds `drv` when active.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (bfm == null) begin
        `uvm_fatal("WIRE", {get_full_name(), ": bfm not injected"})
      end
      if (get_is_active() == UVM_ACTIVE) begin
        drv     = bus_driver::type_id::create("drv", this);
        drv.bfm = bfm;
      end
    endfunction : build_phase
  endclass : bus_agent

  //----------------------------------------------------------------------------
  // Class: soc_env
  //
  // SoC environment storing agents of differing hardware widths in one
  // unparameterized associative map.
  //----------------------------------------------------------------------------
  class soc_env extends uvm_env;
    `uvm_component_utils(soc_env)

    bus_agent agts[soc_port_e];

    // Function: new
    //
    // Constructs `soc_env` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Retrieves CPU and DMA <bus_bfm> handles and injects them into `agts`.
    virtual function void build_phase(uvm_phase phase);
      bus_bfm bfm;
      super.build_phase(phase);
      if (!uvm_config_db#(bus_bfm)::get(this, "", "cpu_bfm", bfm)) begin
        `uvm_fatal("CFG", "soc_env found no bus_bfm published as cpu_bfm")
      end
      agts[SOC_PORT_CPU]     = bus_agent::type_id::create("cpu_agt", this);
      agts[SOC_PORT_CPU].bfm = bfm;
      if (!uvm_config_db#(bus_bfm)::get(this, "", "dma_bfm", bfm)) begin
        `uvm_fatal("CFG", "soc_env found no bus_bfm published as dma_bfm")
      end
      agts[SOC_PORT_DMA]     = bus_agent::type_id::create("dma_agt", this);
      agts[SOC_PORT_DMA].bfm = bfm;
    endfunction : build_phase
  endclass : soc_env
endpackage : cfg_abstract_bfm_pkg
