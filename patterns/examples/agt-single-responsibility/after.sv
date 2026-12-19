//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Single-Responsibility Agent (agt-single-responsibility) — AFTER example.
// One job per class: <spi_driver> drives, <spi_monitor> observes,
// <spi_scoreboard> checks published items, and <spi_agent> composes them.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Interface: spi_if
//
// Plain-signal SPI bus interface (no clocking blocks, no modports).
//------------------------------------------------------------------------------
interface spi_if (
  input logic clk
);
  timeunit 1ns;
  timeprecision 1ps;

  logic cs_n;
  logic mosi;
  logic miso;
endinterface : spi_if

//------------------------------------------------------------------------------
// Package: agt_single_responsibility_pkg
//
// Single-responsibility SPI agent and independent scoreboard example.
//------------------------------------------------------------------------------
package agt_single_responsibility_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  //----------------------------------------------------------------------------
  // Class: spi_item
  //
  // SPI transfer item carrying `mosi`, `miso`, and decoded `is_read` flag.
  //----------------------------------------------------------------------------
  class spi_item extends uvm_sequence_item;
    `uvm_object_utils(spi_item)

    bit [7:0] mosi    = 8'h00;
    bit [7:0] miso    = 8'h00;
    bit       is_read = 1'b0;

    // Function: new
    //
    // Constructs an `spi_item`.
    function new(string name = "spi_item");
      super.new(name);
    endfunction : new

    // Function: do_copy
    //
    // Copies `mosi`, `miso`, and `is_read` from ~rhs~.
    virtual function void do_copy(uvm_object rhs);
      spi_item rhs_t;
      super.do_copy(rhs);
      if ($cast(rhs_t, rhs)) begin
        mosi    = rhs_t.mosi;
        miso    = rhs_t.miso;
        is_read = rhs_t.is_read;
      end
    endfunction : do_copy

    // Function: do_compare
    //
    // Compares `mosi`, `miso`, and `is_read` against ~rhs~.
    virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
      spi_item rhs_t;
      if (!$cast(rhs_t, rhs)) begin
        return 1'b0;
      end
      return super.do_compare(rhs, comparer) &&
             (mosi == rhs_t.mosi) && (miso == rhs_t.miso) && (is_read == rhs_t.is_read);
    endfunction : do_compare

    // Function: convert2string
    //
    // Formats SPI transfer fields for logging.
    virtual function string convert2string();
      return $sformatf("mosi=0x%02h miso=0x%02h is_read=%0b", mosi, miso, is_read);
    endfunction : convert2string
  endclass : spi_item

  //----------------------------------------------------------------------------
  // Class: spi_driver
  //
  // Single-responsibility SPI driver performing only pin-level stimulus.
  //----------------------------------------------------------------------------
  class spi_driver extends uvm_driver#(spi_item);
    `uvm_component_utils(spi_driver)

    virtual spi_if vif;

    // Function: new
    //
    // Constructs `spi_driver` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Retrieves `vif` from `uvm_config_db`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual spi_if)::get(this, "", "vif", vif)) begin
        `uvm_fatal("VIF", "spi_driver found no spi_if published as vif")
      end
    endfunction : build_phase

    // Task: drive
    //
    // Shifts one 8-bit `mosi` frame onto `vif` with no checking or counters.
    virtual task drive(spi_item it);
      vif.cs_n <= 1'b0;
      for (int i = 7; i >= 0; i--) begin
        @(negedge vif.clk);
        vif.mosi <= it.mosi[i];
      end
      @(negedge vif.clk);
      vif.cs_n <= 1'b1;
    endtask : drive
  endclass : spi_driver

  //----------------------------------------------------------------------------
  // Class: spi_monitor
  //
  // Passive SPI monitor observing pins and broadcasting items on `ap`.
  //----------------------------------------------------------------------------
  class spi_monitor extends uvm_monitor;
    `uvm_component_utils(spi_monitor)

    virtual spi_if               vif;
    uvm_analysis_port#(spi_item) ap;

    // Function: new
    //
    // Constructs `spi_monitor` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Creates `ap` and retrieves `vif` from `uvm_config_db`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      ap = new("ap", this);
      if (!uvm_config_db#(virtual spi_if)::get(this, "", "vif", vif)) begin
        `uvm_fatal("VIF", "spi_monitor found no spi_if published as vif")
      end
    endfunction : build_phase

    // Task: run_phase
    //
    // Captures each SPI frame passively and publishes it on `ap`.
    virtual task run_phase(uvm_phase phase);
      spi_item it;
      super.run_phase(phase);
      forever begin
        @(negedge vif.cs_n);
        it = spi_item::type_id::create("it");
        for (int i = 7; i >= 0; i--) begin
          @(posedge vif.clk);
          it.mosi[i] = vif.mosi;
          it.miso[i] = vif.miso;
        end
        it.is_read = it.mosi[7];
        ap.write(it);
      end
    endtask : run_phase
  endclass : spi_monitor

  //----------------------------------------------------------------------------
  // Class: spi_scoreboard
  //
  // Independent checking component subscribing to `spi_item` broadcasts.
  //----------------------------------------------------------------------------
  class spi_scoreboard extends uvm_component;
    `uvm_component_utils(spi_scoreboard)

    uvm_analysis_imp#(spi_item, spi_scoreboard) imp;
    protected bit [7:0]                         m_expect_q[$];

    // Function: new
    //
    // Constructs `spi_scoreboard` and its analysis imp `imp`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
      imp = new("imp", this);
    endfunction : new

    // Function: write
    //
    // Enqueues write payloads and checks subsequent read-back values.
    virtual function void write(spi_item it);
      if (it.is_read == 1'b0) begin
        m_expect_q.push_back(it.mosi);
      end else if (m_expect_q.size() == 32'd0) begin
        `uvm_error("SPI", "read with nothing expected")
      end else if (it.miso != m_expect_q.pop_front()) begin
        `uvm_error("SPI", "read-back mismatch")
      end
    endfunction : write

    // Function: check_phase
    //
    // Verifies no expected read-back transactions remain unmatched at EOT.
    virtual function void check_phase(uvm_phase phase);
      super.check_phase(phase);
      if (m_expect_q.size() != 32'd0) begin
        `uvm_error("SPI", "dropped read-back transactions at EOT")
      end
    endfunction : check_phase
  endclass : spi_scoreboard

  //----------------------------------------------------------------------------
  // Class: spi_agent
  //
  // Agent always building `mon` and building `drv` only in `UVM_ACTIVE` mode.
  //----------------------------------------------------------------------------
  class spi_agent extends uvm_agent;
    `uvm_component_utils(spi_agent)

    spi_driver  drv;
    spi_monitor mon;

    // Function: new
    //
    // Constructs `spi_agent` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Builds `mon` unconditionally and `drv` only when `UVM_ACTIVE`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      mon = spi_monitor::type_id::create("mon", this);
      if (get_is_active() == UVM_ACTIVE) begin
        drv = spi_driver::type_id::create("drv", this);
      end
    endfunction : build_phase
  endclass : spi_agent
endpackage : agt_single_responsibility_pkg
