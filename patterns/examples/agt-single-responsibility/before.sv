//------------------------------------------------------------------------------
//
// FILE: before.sv
//
// Single-Responsibility Agent (agt-single-responsibility) — Intentional BEFORE smell baseline documented with UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
//----------------------------------------------------------------------------
// Interface: spi_if
//
// BEFORE: one class does four jobs. spi_driver drives the pins, compares the
// read-back against an expected queue it fills itself, counts what it saw and
// prints a summary in report_phase. The agent has no monitor, because the
// driver already sees every transfer.
//----------------------------------------------------------------------------
interface spi_if(input logic clk);
  logic cs_n; logic mosi; logic miso;
endinterface
//----------------------------------------------------------------------------
// Class: spi_item
//
// Anti-pattern baseline class `spi_item` for Single-Responsibility Agent (agt-single-responsibility).
//----------------------------------------------------------------------------
class spi_item extends uvm_sequence_item;
  `uvm_object_utils(spi_item)
  bit [7:0] mosi; bit [7:0] miso; bit is_read;   // bit 7 of mosi is the read flag
  // Function: new
  //
  // Constructs `spi_item`.
  function new(string name = "spi_item"); super.new(name); endfunction
endclass
//----------------------------------------------------------------------------
// Class: spi_driver
//
// Anti-pattern baseline class `spi_driver` for Single-Responsibility Agent (agt-single-responsibility).
//----------------------------------------------------------------------------
class spi_driver extends uvm_driver#(spi_item);
  `uvm_component_utils(spi_driver)
  virtual spi_if vif;
  bit [7:0] expect_q[$];                       // SMELL: its own expected data
  int unsigned n_read, n_write, n_bad;         // SMELL: and its own counters
  // Function: new
  //
  // Constructs `spi_driver`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual spi_if)::get(this, "", "vif", vif))
      `uvm_fatal("VIF", "spi_driver found no spi_if published as vif")
  endfunction
  // Task: drive
  //
  // Job 1, the only one that belongs here: turn an item into pin activity.
  task drive(spi_item it);
    vif.cs_n <= 1'b0;
    for (int i = 7; i >= 0; i--) begin
      @(negedge vif.clk); vif.mosi <= it.mosi[i];
      @(posedge vif.clk); it.miso[i] = vif.miso;
    end
    @(negedge vif.clk); vif.cs_n <= 1'b1;
    check(it); count(it);
  endtask
  // Function: check
  //
  // Job 2: checking. Every new check on this protocol edits this class.
  function void check(spi_item it);
    bit [7:0] exp;
    if (it.is_read == 0) expect_q.push_back(it.mosi);
    else if (expect_q.size() == 0) begin
      n_bad++;
      `uvm_error("SPI", "read with no write to compare against")
    end else begin
      exp = expect_q.pop_front();
      if (it.miso != exp) begin
        n_bad++;
        `uvm_error("SPI", "read-back does not match the last write")
      end
    end
  endfunction
  // Function: count
  //
  // Job 3: counting.
  function void count(spi_item it);
    if (it.is_read) n_read++; else n_write++;
  endfunction
  // Function: report_phase
  //
  // Job 4: reporting what it counted.
  function void report_phase(uvm_phase phase);
    `uvm_info("SPI", $sformatf("%0d reads %0d writes %0d bad", n_read, n_write, n_bad), UVM_LOW)
  endfunction
endclass
//----------------------------------------------------------------------------
// Class: spi_agent
//
// Anti-pattern baseline class `spi_agent` for Single-Responsibility Agent (agt-single-responsibility).
//----------------------------------------------------------------------------
class spi_agent extends uvm_agent;
  `uvm_component_utils(spi_agent)
  spi_driver drv;
  // Function: new
  //
  // Constructs `spi_agent`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    // SMELL: no monitor, and is_active is never read. The driver is built
    // whatever the enclosing env asks for, because the checking and the
    // counting are inside it.
    drv = spi_driver::type_id::create("drv", this);
  endfunction
endclass
// This agent cannot be instantiated passively at SoC level. Setting is_active
// to UVM_PASSIVE changes nothing here, and building the agent without its
// driver would remove the checking and the counting with it.
