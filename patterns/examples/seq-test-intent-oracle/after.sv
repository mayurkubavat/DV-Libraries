//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Test-Intent Oracle (seq-test-intent-oracle) — AFTER example.
// The test declares minimum expected observations up front in
// <intent_tracker>; `check_phase` fails loudly if stimulus fails to reach any
// declared minimum (preventing silent false-pass tests).
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: seq_test_intent_oracle_pkg
//
// Test-intent oracle preventing vacuous passing tests.
//------------------------------------------------------------------------------
package seq_test_intent_oracle_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  // Enum: intent_id_e
  //
  // Typed intent event keys tracked by <intent_tracker>.
  typedef enum bit [1:0] {
    INTENT_MASK_LEGAL = 2'd0,
    INTENT_IRQ_RAISED = 2'd1,
    INTENT_SB_COMPARE = 2'd2
  } intent_id_e;

  //----------------------------------------------------------------------------
  // Class: irq_item
  //
  // Interrupt transaction carrying a 4-bit mask (retaining the zero-mask
  // defect from `before.sv` so the intent oracle catches it).
  //----------------------------------------------------------------------------
  class irq_item extends uvm_sequence_item;
    `uvm_object_utils(irq_item)

    rand bit [3:0] mask;

    constraint mask_c {
      mask inside {4'h0};
    }

    // Function: new
    //
    // Constructs an `irq_item`.
    function new(string name = "irq_item");
      super.new(name);
    endfunction : new

    // Function: do_copy
    //
    // Copies `mask` from ~rhs~.
    virtual function void do_copy(uvm_object rhs);
      irq_item rhs_t;
      super.do_copy(rhs);
      if ($cast(rhs_t, rhs)) begin
        mask = rhs_t.mask;
      end
    endfunction : do_copy

    // Function: do_compare
    //
    // Compares `mask` against ~rhs~.
    virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
      irq_item rhs_t;
      if (!$cast(rhs_t, rhs)) begin
        return 1'b0;
      end
      return super.do_compare(rhs, comparer) && (mask == rhs_t.mask);
    endfunction : do_compare

    // Function: convert2string
    //
    // Formats `mask` for logging.
    virtual function string convert2string();
      return $sformatf("mask=0x%01h", mask);
    endfunction : convert2string
  endclass : irq_item

  //----------------------------------------------------------------------------
  // Class: irq_seq
  //
  // Sequence generating eight randomized <irq_item> transactions.
  //----------------------------------------------------------------------------
  class irq_seq extends uvm_sequence#(irq_item);
    `uvm_object_utils(irq_seq)

    localparam int unsigned NUM_ITEMS = 32'd8;

    irq_item sent[$];

    // Function: new
    //
    // Constructs `irq_seq`.
    function new(string name = "irq_seq");
      super.new(name);
    endfunction : new

    // Task: body
    //
    // Generates `NUM_ITEMS` randomized transactions into `sent`.
    extern virtual task body();
  endclass : irq_seq

  task irq_seq::body();
    irq_item it;
    repeat (NUM_ITEMS) begin
      it = irq_item::type_id::create("it");
      if (it.randomize() == 0) begin
        `uvm_fatal("SEQ", "irq_item randomize failed")
      end
      sent.push_back(it);
    end
  endtask : body

  //----------------------------------------------------------------------------
  // Class: intent_tracker
  //
  // Component storing declared minimum observation counts and raising one
  // `uvm_error` per unmet intent in `check_phase`.
  //----------------------------------------------------------------------------
  class intent_tracker extends uvm_component;
    `uvm_component_utils(intent_tracker)

    protected int unsigned m_want[intent_id_e];
    protected int unsigned m_seen[intent_id_e];

    // Function: new
    //
    // Constructs `intent_tracker` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: expect_min
    //
    // Declares that intent ~id~ must be observed at least ~n~ times.
    virtual function void expect_min(intent_id_e id, int unsigned n);
      m_want[id] = n;
      m_seen[id] = 32'd0;
    endfunction : expect_min

    // Function: hit
    //
    // Records one observation of intent ~id~.
    virtual function void hit(intent_id_e id);
      if (m_seen.exists(id) != 0) begin
        m_seen[id] = m_seen[id] + 32'd1;
      end
    endfunction : hit

    // Function: check_phase
    //
    // Flags every intent whose observed count fell below its declared minimum.
    virtual function void check_phase(uvm_phase phase);
      super.check_phase(phase);
      foreach (m_want[id]) begin
        if (m_seen[id] < m_want[id]) begin
          `uvm_error("INTENT", $sformatf("observed fewer than declared for %s", id.name()))
        end
      end
    endfunction : check_phase
  endclass : intent_tracker

  //----------------------------------------------------------------------------
  // Class: irq_monitor
  //
  // Monitor recording legal-mask and irq-raised hits into <intent_tracker>.
  //----------------------------------------------------------------------------
  class irq_monitor extends uvm_monitor;
    `uvm_component_utils(irq_monitor)

    uvm_analysis_port#(irq_item) ap;
    intent_tracker               intent = null;

    // Function: new
    //
    // Constructs `irq_monitor` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Verifies `intent` injection and creates `ap`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (intent == null) begin
        `uvm_fatal("INTENT", "irq_monitor was wired no intent_tracker")
      end
      ap = new("ap", this);
    endfunction : build_phase

    // Function: observe
    //
    // Logs mask checks and forwards non-zero interrupts on `ap`.
    virtual function void observe(irq_item it);
      intent.hit(INTENT_MASK_LEGAL);
      if (it.mask != 4'h0) begin
        intent.hit(INTENT_IRQ_RAISED);
        ap.write(it);
      end
    endfunction : observe
  endclass : irq_monitor

  //----------------------------------------------------------------------------
  // Class: irq_scoreboard
  //
  // Scoreboard checking observed IRQ masks, rejecting spurious IRQs, and
  // verifying zero leftover expectations at EOT.
  //----------------------------------------------------------------------------
  class irq_scoreboard extends uvm_component;
    `uvm_component_utils(irq_scoreboard)

    uvm_analysis_imp#(irq_item, irq_scoreboard) imp;
    bit [3:0]                                   expect_q[$];
    intent_tracker                              intent = null;

    // Function: new
    //
    // Constructs `irq_scoreboard` and its analysis imp `imp`.
    function new(string name, uvm_component parent);
      super.new(name, parent);
      imp = new("imp", this);
    endfunction : new

    // Function: build_phase
    //
    // Verifies `intent` was injected prior to build.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (intent == null) begin
        `uvm_fatal("INTENT", "irq_scoreboard was wired no intent_tracker")
      end
    endfunction : build_phase

    // Function: write
    //
    // Compares an observed IRQ against `expect_q`, flagging spurious IRQs.
    extern virtual function void write(irq_item it);

    // Function: check_phase
    //
    // Verifies all expected IRQs were observed before end-of-test.
    virtual function void check_phase(uvm_phase phase);
      super.check_phase(phase);
      if (expect_q.size() != 32'd0) begin
        `uvm_error("IRQ", "dropped expected IRQs at EOT")
      end
    endfunction : check_phase
  endclass : irq_scoreboard

  function void irq_scoreboard::write(irq_item it);
    if (expect_q.size() == 32'd0) begin
      `uvm_error("IRQ", "spurious IRQ observed with empty expect_q")
      return;
    end
    intent.hit(INTENT_SB_COMPARE);
    if (it.mask != expect_q.pop_front()) begin
      `uvm_error("IRQ", "mask mismatch")
    end
  endfunction : write

  //----------------------------------------------------------------------------
  // Class: irq_test
  //
  // Test declaring minimum intent counts before running `irq_seq`.
  //----------------------------------------------------------------------------
  class irq_test extends uvm_test;
    `uvm_component_utils(irq_test)

    irq_monitor    mon;
    irq_scoreboard sb;
    intent_tracker intent;

    // Function: new
    //
    // Constructs `irq_test` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Instantiates `intent`, `mon`, and `sb` and injects `intent`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      intent     = intent_tracker::type_id::create("intent", this);
      mon        = irq_monitor::type_id::create("mon", this);
      mon.intent = intent;
      sb         = irq_scoreboard::type_id::create("sb", this);
      sb.intent  = intent;
    endfunction : build_phase

    // Function: connect_phase
    //
    // Connects `mon.ap` to `sb.imp`.
    virtual function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      mon.ap.connect(sb.imp);
    endfunction : connect_phase

    // Task: run_phase
    //
    // Declares minimum intent thresholds and drives `irq_seq` observations.
    extern virtual task run_phase(uvm_phase phase);
  endclass : irq_test

  task irq_test::run_phase(uvm_phase phase);
    irq_seq seq = irq_seq::type_id::create("seq");
    super.run_phase(phase);
    intent.expect_min(INTENT_MASK_LEGAL, 32'd8);
    intent.expect_min(INTENT_IRQ_RAISED, 32'd4);
    intent.expect_min(INTENT_SB_COMPARE, 32'd4);
    seq.body();
    foreach (seq.sent[i]) begin
      if (seq.sent[i].mask != 4'h0) begin
        sb.expect_q.push_back(seq.sent[i].mask);
      end
      mon.observe(seq.sent[i]);
    end
  endtask : run_phase
endpackage : seq_test_intent_oracle_pkg
