`include "uvm_macros.svh"
import uvm_pkg::*;
// BEFORE: the test runs a sequence, feeds the observation points and ends. Nothing in
// it records what the run must observe, so a run that observes nothing still passes.
class irq_item extends uvm_sequence_item;
  `uvm_object_utils(irq_item)
  rand bit [3:0] mask;   // one request bit per interrupt source
  // SMELL: the constraint was tightened to hold the reserved sources idle, and 4'h0
  // is now the only legal mask, so no source in this test ever requests.
  constraint c_mask { mask inside {4'h0}; }
  function new(string name = "irq_item"); super.new(name); endfunction
endclass
class irq_seq extends uvm_sequence#(irq_item);
  `uvm_object_utils(irq_seq)
  irq_item sent[$];
  function new(string name = "irq_seq"); super.new(name); endfunction
  task body(); irq_item it;
    repeat (8) begin it = irq_item::type_id::create("it");
      if (it.randomize() == 0) `uvm_fatal("SEQ", "irq_item randomize failed")
      sent.push_back(it); end endtask
endclass
class irq_monitor extends uvm_monitor;
  `uvm_component_utils(irq_monitor)
  uvm_analysis_port#(irq_item) ap;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    ap = new("ap", this); endfunction
  // Publishes only what the controller raised, which is what a monitor should do and
  // the reason the scoreboard below can be starved without anyone noticing.
  function void observe(irq_item it);
    if (it.mask != 4'h0) ap.write(it);
  endfunction
endclass
class irq_scoreboard extends uvm_component;
  `uvm_component_utils(irq_scoreboard)
  uvm_analysis_imp#(irq_item, irq_scoreboard) imp; bit [3:0] expect_q[$];
  function new(string name, uvm_component parent);
    super.new(name, parent); imp = new("imp", this); endfunction
  // SMELL: the compare runs only when both sides have an item. Nothing is raised, so
  // write is never reached, zero compares run, no uvm_error is printed, and the
  // regression reads the absence of an error as a pass.
  function void write(irq_item it); if (expect_q.size() == 0) return;
    if (it.mask != expect_q.pop_front()) `uvm_error("IRQ", "mask mismatch")
  endfunction
endclass
class irq_test extends uvm_test;
  `uvm_component_utils(irq_test)
  irq_monitor mon; irq_scoreboard sb;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    mon = irq_monitor::type_id::create("mon", this);
    sb = irq_scoreboard::type_id::create("sb", this); endfunction
  function void connect_phase(uvm_phase phase); mon.ap.connect(sb.imp); endfunction
  // SMELL: the test states no expectation. It runs the sequence, records in sb.expect_q
  // the masks it expects to see raised, feeds each item to the monitor and ends, so its
  // only failure path is a uvm_error from a scoreboard nothing ever reaches.
  task run_phase(uvm_phase phase);
    irq_seq seq = irq_seq::type_id::create("seq");
    seq.body();
    foreach (seq.sent[i]) begin
      if (seq.sent[i].mask != 4'h0) sb.expect_q.push_back(seq.sent[i].mask);
      mon.observe(seq.sent[i]); end
  endtask
endclass
