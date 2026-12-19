//------------------------------------------------------------------------------
//
// FILE: after.sv
//
// Driver as Protocol State Machine (agt-driver-state-machine) — AFTER example.
// One class per protocol state; the driver loop runs the active state and
// transitions to the state returned by `next()`.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

//------------------------------------------------------------------------------
// Package: agt_driver_state_machine_pkg
//
// State-machine protocol driver pattern example.
//------------------------------------------------------------------------------
package agt_driver_state_machine_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;

  // Enum: link_state_e
  //
  // Protocol state identifiers indexing the state table in <link_driver>.
  typedef enum bit [1:0] {
    LINK_ST_IDLE = 2'd0,
    LINK_ST_ADDR = 2'd1,
    LINK_ST_DATA = 2'd2,
    LINK_ST_RESP = 2'd3
  } link_state_e;

  //----------------------------------------------------------------------------
  // Class: link_item
  //
  // Link transaction carrying address, data payload, and response code.
  //----------------------------------------------------------------------------
  class link_item extends uvm_sequence_item;
    `uvm_object_utils(link_item)

    bit [7:0] addr = 8'h00;
    bit [7:0] data = 8'h00;
    bit [1:0] resp = 2'b00;

    // Function: new
    //
    // Constructs a `link_item` transaction.
    function new(string name = "link_item");
      super.new(name);
    endfunction : new

    // Function: do_copy
    //
    // Copies `addr`, `data`, and `resp` from ~rhs~.
    virtual function void do_copy(uvm_object rhs);
      link_item rhs_t;
      super.do_copy(rhs);
      if ($cast(rhs_t, rhs)) begin
        addr = rhs_t.addr;
        data = rhs_t.data;
        resp = rhs_t.resp;
      end
    endfunction : do_copy

    // Function: do_compare
    //
    // Compares `addr`, `data`, and `resp` against ~rhs~.
    virtual function bit do_compare(uvm_object rhs, uvm_comparer comparer);
      link_item rhs_t;
      if (!$cast(rhs_t, rhs)) begin
        return 1'b0;
      end
      return super.do_compare(rhs, comparer) &&
             (addr == rhs_t.addr) && (data == rhs_t.data) && (resp == rhs_t.resp);
    endfunction : do_compare

    // Function: convert2string
    //
    // Formats `link_item` fields for diagnostic logs.
    virtual function string convert2string();
      return $sformatf("addr=0x%02h data=0x%02h resp=%02b", addr, data, resp);
    endfunction : convert2string
  endclass : link_item

  typedef class link_driver;

  //----------------------------------------------------------------------------
  // Class: link_state
  //
  // Abstract protocol state base class — the extension point instead of
  // subclassing <link_driver>.
  //----------------------------------------------------------------------------
  virtual class link_state extends uvm_object;
    // Function: new
    //
    // Constructs a protocol state object.
    function new(string name = "link_state");
      super.new(name);
    endfunction : new

    // Task: run
    //
    // Executes one phase of the protocol transfer using ~drv~ and ~it~.
    pure virtual task run(link_driver drv, link_item it);

    // Function: next
    //
    // Returns the successor <link_state> registered in ~drv~.
    pure virtual function link_state next(link_driver drv);
  endclass : link_state

  //----------------------------------------------------------------------------
  // Class: idle_state
  //
  // Idle protocol state resetting the beat counter before address phase.
  //----------------------------------------------------------------------------
  class idle_state extends link_state;
    `uvm_object_utils(idle_state)

    // Function: new
    //
    // Constructs `idle_state`.
    function new(string name = "idle_state");
      super.new(name);
    endfunction : new

    // Task: run
    //
    // Waits one idle cycle and resets the driver's beat counter.
    virtual task run(link_driver drv, link_item it);
      #10ns;
      drv.reset_beat();
    endtask : run

    // Function: next
    //
    // Transitions to `LINK_ST_ADDR`.
    virtual function link_state next(link_driver drv);
      return drv.get_state(LINK_ST_ADDR);
    endfunction : next
  endclass : idle_state

  //----------------------------------------------------------------------------
  // Class: addr_state
  //
  // Address-phase state populating the transaction address.
  //----------------------------------------------------------------------------
  class addr_state extends link_state;
    `uvm_object_utils(addr_state)

    // Function: new
    //
    // Constructs `addr_state`.
    function new(string name = "addr_state");
      super.new(name);
    endfunction : new

    // Task: run
    //
    // Drives the address phase onto ~it~.
    virtual task run(link_driver drv, link_item it);
      #10ns;
      it.addr = 8'hA0;
    endtask : run

    // Function: next
    //
    // Transitions to `LINK_ST_DATA`.
    virtual function link_state next(link_driver drv);
      return drv.get_state(LINK_ST_DATA);
    endfunction : next
  endclass : addr_state

  //----------------------------------------------------------------------------
  // Class: data_state
  //
  // Data-burst state advancing four beats on ~drv~.
  //----------------------------------------------------------------------------
  class data_state extends link_state;
    `uvm_object_utils(data_state)

    localparam int unsigned BEATS_PER_BURST = 32'd4;

    // Function: new
    //
    // Constructs `data_state`.
    function new(string name = "data_state");
      super.new(name);
    endfunction : new

    // Task: run
    //
    // Drives four data beats using the driver's beat counter accessors.
    virtual task run(link_driver drv, link_item it);
      while (drv.get_beat() < BEATS_PER_BURST) begin
        #10ns;
        it.data = it.data + 8'(drv.get_beat());
        drv.inc_beat();
      end
    endtask : run

    // Function: next
    //
    // Transitions to `LINK_ST_RESP`.
    virtual function link_state next(link_driver drv);
      return drv.get_state(LINK_ST_RESP);
    endfunction : next
  endclass : data_state

  //----------------------------------------------------------------------------
  // Class: resp_state
  //
  // Response-phase state sampling `resp_in` and flagging error responses.
  //----------------------------------------------------------------------------
  class resp_state extends link_state;
    `uvm_object_utils(resp_state)

    // Function: new
    //
    // Constructs `resp_state`.
    function new(string name = "resp_state");
      super.new(name);
    endfunction : new

    // Task: run
    //
    // Samples response status and reports non-OKAY responses.
    virtual task run(link_driver drv, link_item it);
      #10ns;
      it.resp = drv.get_resp_in();
      if (it.resp != 2'b00) begin
        `uvm_error("LNK", "error response")
      end
    endtask : run

    // Function: next
    //
    // Transitions back to `LINK_ST_IDLE`.
    virtual function link_state next(link_driver drv);
      return drv.get_state(LINK_ST_IDLE);
    endfunction : next
  endclass : resp_state

  //----------------------------------------------------------------------------
  // Class: link_driver
  //
  // Protocol driver executing a table of pluggable <link_state> objects.
  //----------------------------------------------------------------------------
  class link_driver extends uvm_driver#(link_item);
    `uvm_component_utils(link_driver)

    protected link_state   m_states[link_state_e];
    protected int unsigned m_beat    = 32'd0;
    protected bit [1:0]    m_resp_in = 2'b00;

    // Function: new
    //
    // Constructs `link_driver` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: set_state
    //
    // Registers state handler ~st~ for state identifier ~id~.
    virtual function void set_state(link_state_e id, link_state st);
      m_states[id] = st;
    endfunction : set_state

    // Function: get_state
    //
    // Returns the registered state handler for ~id~.
    virtual function link_state get_state(link_state_e id);
      return m_states[id];
    endfunction : get_state

    // Function: reset_beat
    //
    // Resets the current burst beat counter to zero.
    virtual function void reset_beat();
      m_beat = 32'd0;
    endfunction : reset_beat

    // Function: inc_beat
    //
    // Increments the current burst beat counter by one.
    virtual function void inc_beat();
      m_beat++;
    endfunction : inc_beat

    // Function: get_beat
    //
    // Returns the current burst beat index.
    virtual function int unsigned get_beat();
      return m_beat;
    endfunction : get_beat

    // Function: get_resp_in
    //
    // Returns the sampled response code.
    virtual function bit [1:0] get_resp_in();
      return m_resp_in;
    endfunction : get_resp_in

    // Function: build_phase
    //
    // Populates the default state handlers for IDLE, ADDR, DATA, and RESP.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      m_states[LINK_ST_IDLE] = idle_state::type_id::create("idle");
      m_states[LINK_ST_ADDR] = addr_state::type_id::create("addr");
      m_states[LINK_ST_DATA] = data_state::type_id::create("data");
      m_states[LINK_ST_RESP] = resp_state::type_id::create("resp");
    endfunction : build_phase

    // Task: run_phase
    //
    // Runs the active protocol state and advances to `st.next(this)` without a
    // monolithic `case` statement.
    virtual task run_phase(uvm_phase phase);
      link_item  it = link_item::type_id::create("it");
      link_state st = m_states[LINK_ST_IDLE];
      super.run_phase(phase);
      forever begin
        st.run(this, it);
        st = st.next(this);
      end
    endtask : run_phase
  endclass : link_driver

  //----------------------------------------------------------------------------
  // Class: bad_resp_state
  //
  // Error-injection variant replacing only <resp_state> without subclassing
  // <link_driver>.
  //----------------------------------------------------------------------------
  class bad_resp_state extends resp_state;
    `uvm_object_utils(bad_resp_state)

    // Function: new
    //
    // Constructs `bad_resp_state`.
    function new(string name = "bad_resp_state");
      super.new(name);
    endfunction : new

    // Task: run
    //
    // Injects an error response (`2'b11`) on ~it~.
    virtual task run(link_driver drv, link_item it);
      #10ns;
      it.resp = 2'b11;
    endtask : run
  endclass : bad_resp_state

  //----------------------------------------------------------------------------
  // Class: link_test
  //
  // Test demonstrating single-state replacement via `set_state` (in full UVM,
  // `set_type_override_by_type(resp_state::get_type(), bad_resp_state::get_type())`).
  //----------------------------------------------------------------------------
  class link_test extends uvm_test;
    `uvm_component_utils(link_test)

    link_driver drv;

    // Function: new
    //
    // Constructs `link_test` under ~parent~.
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction : new

    // Function: build_phase
    //
    // Instantiates `drv`.
    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      drv = link_driver::type_id::create("drv", this);
    endfunction : build_phase

    // Function: end_of_elaboration_phase
    //
    // Swaps only the RESP state handler to <bad_resp_state>.
    virtual function void end_of_elaboration_phase(uvm_phase phase);
      super.end_of_elaboration_phase(phase);
      drv.set_state(LINK_ST_RESP, bad_resp_state::type_id::create("bad_resp"));
    endfunction : end_of_elaboration_phase
  endclass : link_test
endpackage : agt_driver_state_machine_pkg
