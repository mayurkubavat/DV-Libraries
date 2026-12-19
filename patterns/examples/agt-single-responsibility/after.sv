`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: one job per class. spi_driver drives, spi_monitor observes and publishes,
// spi_scoreboard compares what the monitor published, and spi_agent composes them.
interface spi_if(input logic clk);
  logic cs_n; logic mosi; logic miso;
endinterface
class spi_item extends uvm_sequence_item;
  `uvm_object_utils(spi_item)
  bit [7:0] mosi; bit [7:0] miso; bit is_read;   // bit 7 of mosi is the read flag
  function new(string name = "spi_item"); super.new(name); endfunction
endclass
class spi_driver extends uvm_driver#(spi_item);
  `uvm_component_utils(spi_driver)
  virtual spi_if vif;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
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
endclass
class spi_monitor extends uvm_monitor;
  `uvm_component_utils(spi_monitor)
  virtual spi_if vif;
  uvm_analysis_port#(spi_item) ap;   // KEY MOVE: observation leaves the driver
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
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
endclass
// KEY MOVE: the check is a component of its own. It subscribes to whatever
// publishes spi_item, so it needs a monitor to run and never needs a driver.
class spi_scoreboard extends uvm_component;
  `uvm_component_utils(spi_scoreboard)
  uvm_analysis_imp#(spi_item, spi_scoreboard) imp;
  bit [7:0] expect_q[$];
  function new(string name, uvm_component parent);
    super.new(name, parent); imp = new("imp", this);
  endfunction
  function void write(spi_item it);
    if (it.is_read == 0) expect_q.push_back(it.mosi);
    else if (expect_q.size() == 0) `uvm_error("SPI", "read with nothing expected")
    else if (it.miso != expect_q.pop_front()) `uvm_error("SPI", "read-back mismatch")
  endfunction
endclass
class spi_agent extends uvm_agent;
  `uvm_component_utils(spi_agent)
  spi_driver drv; spi_monitor mon;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    mon = spi_monitor::type_id::create("mon", this);          // always built
    if (is_active == UVM_ACTIVE) drv = spi_driver::type_id::create("drv", this);
  endfunction
endclass
// Passive reuse is the is_active branch above plus one line in the enclosing env:
// uvm_config_db#(uvm_active_passive_enum)::set(this, "spi_agt", "is_active", UVM_PASSIVE);
// the monitor is still built, and mon.ap.connect(sb.imp) is the connect the stub lacks.
