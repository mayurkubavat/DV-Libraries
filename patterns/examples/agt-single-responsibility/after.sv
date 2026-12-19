//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Single-Responsibility Agent (agt-single-responsibility) — Recommended AFTER implementation demonstrating UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: one job per class. spi_driver drives, spi_monitor observes and publishes,
// spi_scoreboard compares what the monitor published, and spi_agent composes them.
interface spi_if(input logic clk);
  logic cs_n; logic mosi; logic miso;
endinterface : spi_if
//----------------------------------------------------------------------------
// Class: spi_item
//
// Single-Responsibility Agent (agt-single-responsibility) reference class `spi_item`.
//----------------------------------------------------------------------------
class spi_item extends uvm_sequence_item;
  `uvm_object_utils(spi_item)
  bit [7:0] mosi; bit [7:0] miso; bit is_read;   // bit 7 of mosi is the read flag
  // Function: new
  //
  // Constructs `spi_item`.
  function new(string name = "spi_item"); super.new(name); endfunction : new
endclass : spi_item
//----------------------------------------------------------------------------
// Class: spi_driver
//
// Single-Responsibility Agent (agt-single-responsibility) reference class `spi_driver`.
//----------------------------------------------------------------------------
class spi_driver extends uvm_driver#(spi_item);
  `uvm_component_utils(spi_driver)
  virtual spi_if vif;
  // Function: new
  //
  // Constructs `spi_driver`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual spi_if)::get(this, "", "vif", vif))
      `uvm_fatal("VIF", "spi_driver found no spi_if published as vif")
  endfunction
  // KEY MOVE: the class is this task. No compare, no counter, no report_phase.
  task drive(spi_item it);
    vif.cs_n <= 1'b0;
    for (int i = 7; i >= 0; i--) @(negedge vif.clk) vif.mosi <= it.mosi[i];
    @(negedge vif.clk); vif.cs_n <= 1'b1;
  endtask
endclass : spi_driver
//----------------------------------------------------------------------------
// Class: spi_monitor
//
// Single-Responsibility Agent (agt-single-responsibility) reference class `spi_monitor`.
//----------------------------------------------------------------------------
class spi_monitor extends uvm_monitor;
  `uvm_component_utils(spi_monitor)
  virtual spi_if vif;
  uvm_analysis_port#(spi_item) ap;   // KEY MOVE: observation leaves the driver
  // Function: new
  //
  // Constructs `spi_monitor`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    ap = new("ap", this);
    if (!uvm_config_db#(virtual spi_if)::get(this, "", "vif", vif))
      `uvm_fatal("VIF", "spi_monitor found no spi_if published as vif")
  endfunction
  // Reads vif and assigns nothing to it, so a second instance drives no pin.
  task run_phase(uvm_phase phase);
    spi_item it;
    forever begin
      @(negedge vif.cs_n); it = spi_item::type_id::create("it");
      for (int i = 7; i >= 0; i--) begin
        @(posedge vif.clk); it.mosi[i] = vif.mosi; it.miso[i] = vif.miso;
      end
      it.is_read = it.mosi[7]; ap.write(it);
    end
  endtask
endclass : spi_monitor
// KEY MOVE: the check is a component of its own. It subscribes to whatever
// publishes spi_item, so it needs a monitor to run and never needs a driver.
class spi_scoreboard extends uvm_component;
  `uvm_component_utils(spi_scoreboard)
  uvm_analysis_imp#(spi_item, spi_scoreboard) imp;
  bit [7:0] expect_q[$];
  // Function: new
  //
  // Constructs `spi_scoreboard`.
  function new(string name, uvm_component parent);
    super.new(name, parent); imp = new("imp", this);
  endfunction
  // Function: write
  //
  // Executes `write`.
  function void write(spi_item it);
    if (it.is_read == 0) expect_q.push_back(it.mosi);
    else if (expect_q.size() == 0) `uvm_error("SPI", "read with nothing expected")
    else if (it.miso != expect_q.pop_front()) `uvm_error("SPI", "read-back mismatch")
  endfunction : write
  // Function: check_phase
  //
  // Verifies all expected transactions were observed before end-of-test.
  function void check_phase(uvm_phase phase);
    super.check_phase(phase);
    if (expect_q.size() != 0) `uvm_error("SPI", "dropped read-back transactions at EOT")
  endfunction : check_phase
endclass : spi_scoreboard
//----------------------------------------------------------------------------
// Class: spi_agent
//
// Single-Responsibility Agent (agt-single-responsibility) reference class `spi_agent`.
//----------------------------------------------------------------------------
class spi_agent extends uvm_agent;
  `uvm_component_utils(spi_agent)
  spi_driver drv; spi_monitor mon;
  // Function: new
  //
  // Constructs `spi_agent`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    mon = spi_monitor::type_id::create("mon", this);          // always built
    if (is_active == UVM_ACTIVE) drv = spi_driver::type_id::create("drv", this);
  endfunction
endclass : spi_agent
// Passive reuse is the is_active branch above plus one line in the enclosing env:
// uvm_config_db#(uvm_active_passive_enum)::set(this, "spi_agt", "is_active", UVM_PASSIVE);
// the monitor is still built, and mon.ap.connect(sb.imp) is the connect the stub lacks.
