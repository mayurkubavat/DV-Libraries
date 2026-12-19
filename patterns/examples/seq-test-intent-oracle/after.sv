//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Test-Intent Oracle (seq-test-intent-oracle) — Recommended AFTER implementation demonstrating UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: the test declares what the run must observe before the stimulus runs. The
// stimulus is before.sv's, so this run misses two declarations and says which two.
class irq_item extends uvm_sequence_item;
  `uvm_object_utils(irq_item)
  rand bit [3:0] mask; constraint c_mask { mask inside {4'h0}; }   // before.sv's defect
  // Function: new
  //
  // Constructs `irq_item`.
  function new(string name = "irq_item"); super.new(name); endfunction : new
endclass : irq_item
//----------------------------------------------------------------------------
// Class: irq_seq
//
// Test-Intent Oracle (seq-test-intent-oracle) reference class `irq_seq`.
//----------------------------------------------------------------------------
class irq_seq extends uvm_sequence#(irq_item);
  `uvm_object_utils(irq_seq)
  irq_item sent[$];
  // Function: new
  //
  // Constructs `irq_seq`.
  function new(string name = "irq_seq"); super.new(name); endfunction : new
  // Task: body
  //
  // Executes `body`.
  task body(); irq_item it;
    repeat (8) begin it = irq_item::type_id::create("it");
      if (it.randomize() == 0) `uvm_fatal("SEQ", "irq_item randomize failed")
      sent.push_back(it); end endtask
endclass : irq_seq
// KEY MOVE: one component holds the declared minimums beside the observed counts and
// raises one uvm_error per minimum the run did not reach.
class intent_tracker extends uvm_component;
  `uvm_component_utils(intent_tracker)
  int unsigned want[string]; int unsigned seen[string];
  // Function: new
  //
  // Constructs `intent_tracker`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: expect_min
  //
  // Executes `expect_min`.
  function void expect_min(string nm, int unsigned n); want[nm] = n; seen[nm] = 0; endfunction : expect_min
  // Function: hit
  //
  // Executes `hit`.
  function void hit(string nm); if (seen.exists(nm) != 0) seen[nm] = seen[nm] + 1; endfunction : hit
  // Function: check_phase
  //
  // UVM `check_phase` hook.
  function void check_phase(uvm_phase phase);
    foreach (want[nm])
      if (seen[nm] < want[nm]) `uvm_error("INTENT", {"observed fewer than declared: ", nm})
  endfunction
endclass : intent_tracker
//----------------------------------------------------------------------------
// Class: irq_monitor
//
// Test-Intent Oracle (seq-test-intent-oracle) reference class `irq_monitor`.
//----------------------------------------------------------------------------
class irq_monitor extends uvm_monitor;
  `uvm_component_utils(irq_monitor)
  uvm_analysis_port#(irq_item) ap; intent_tracker intent;
  // Function: new
  //
  // Constructs `irq_monitor`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (intent == null) `uvm_fatal("INTENT", "irq_monitor was wired no intent_tracker")
    ap = new("ap", this); endfunction
  // Function: observe
  //
  // Executes `observe`.
  function void observe(irq_item it);
    intent.hit("a_mask_legal");   // where the mask-encoding assertion is attempted
    if (it.mask != 4'h0) begin intent.hit("irq_raised"); ap.write(it); end
  endfunction
endclass : irq_monitor
//----------------------------------------------------------------------------
// Class: irq_scoreboard
//
// Test-Intent Oracle (seq-test-intent-oracle) reference class `irq_scoreboard`.
//----------------------------------------------------------------------------
class irq_scoreboard extends uvm_component;
  `uvm_component_utils(irq_scoreboard)
  uvm_analysis_imp#(irq_item, irq_scoreboard) imp; bit [3:0] expect_q[$]; intent_tracker intent;
  // Function: new
  //
  // Constructs `irq_scoreboard`.
  function new(string name, uvm_component parent);
    super.new(name, parent); imp = new("imp", this); endfunction
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (intent == null) `uvm_fatal("INTENT", "irq_scoreboard was wired no intent_tracker")
  endfunction
  // Function: write
  //
  // Executes `write`.
  function void write(irq_item it);
    if (expect_q.size() == 0) begin
      `uvm_error("IRQ", "spurious IRQ observed with empty expect_q")
      return;
    end
    intent.hit("sb_compares");   // counted where the compare actually happens
    if (it.mask != expect_q.pop_front()) `uvm_error("IRQ", "mask mismatch")
  endfunction : write
  // Function: check_phase
  //
  // Verifies all expected IRQs were observed before end-of-test.
  function void check_phase(uvm_phase phase);
    super.check_phase(phase);
    if (expect_q.size() != 0) `uvm_error("IRQ", "dropped expected IRQs at EOT")
  endfunction : check_phase
endclass : irq_scoreboard
//----------------------------------------------------------------------------
// Class: irq_test
//
// Test-Intent Oracle (seq-test-intent-oracle) reference class `irq_test`.
//----------------------------------------------------------------------------
class irq_test extends uvm_test;
  `uvm_component_utils(irq_test)
  irq_monitor mon; irq_scoreboard sb; intent_tracker intent;
  // Function: new
  //
  // Constructs `irq_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction : new
  // Function: build_phase
  //
  // UVM `build_phase` hook.
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    intent = intent_tracker::type_id::create("intent", this);
    mon = irq_monitor::type_id::create("mon", this); mon.intent = intent;
    sb = irq_scoreboard::type_id::create("sb", this); sb.intent = intent; endfunction
  // Function: connect_phase
  //
  // UVM `connect_phase` hook.
  function void connect_phase(uvm_phase phase); mon.ap.connect(sb.imp); endfunction : connect_phase
  // KEY MOVE: three declarations, made before the stimulus and read by check_phase.
  task run_phase(uvm_phase phase);
    irq_seq seq = irq_seq::type_id::create("seq");
    intent.expect_min("a_mask_legal", 8); intent.expect_min("irq_raised", 4);
    intent.expect_min("sb_compares", 4); seq.body();
    foreach (seq.sent[i]) begin
      if (seq.sent[i].mask != 4'h0) sb.expect_q.push_back(seq.sent[i].mask);
      mon.observe(seq.sent[i]); end
  endtask
endclass : irq_test
