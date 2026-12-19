//------------------------------------------------------------------------------
// File: test_std_perf_uvm.sv
// Description: UVM 2020.3.1 verification test for std_perf_uvm_pkg.
//------------------------------------------------------------------------------

`include "uvm_macros.svh"

module tb_top;
  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  import std_perf_pkg::*;
  import std_perf_uvm_pkg::*;

  class axi_item extends uvm_sequence_item;
    `uvm_object_utils(axi_item)
    int unsigned id;
    int unsigned bytes_n = 64;
    longint      ts_beg  = -1;
    longint      ts_end  = -1;

    function new(string name = "axi_item");
      super.new(name);
    endfunction : new
  endclass : axi_item

  class axi_perf_txn extends std_perf_txn #(axi_item);
    function new(string name = "uvm.axi.rd");
      super.new(name, "", 100);
    endfunction : new

    virtual function longint key(axi_item t);
      return longint'(t.id);
    endfunction : key

    virtual function longint bytes(axi_item t);
      return longint'(t.bytes_n);
    endfunction : bytes
  endclass : axi_perf_txn

  class test_std_perf_uvm extends uvm_test;
    `uvm_component_utils(test_std_perf_uvm)

    uvm_analysis_port #(axi_item)      ar_ap;
    uvm_analysis_port #(axi_item)      r_ap;
    axi_perf_txn                       rd_txn;
    std_perf_subscriber #(axi_item)   req_sub;
    std_perf_subscriber #(axi_item)   rsp_sub;
    std_perf_component                  perf_comp;
    std_perf_watchdog                 lat_watch;

    function new(string name = "test_std_perf_uvm", uvm_component parent = null);
      super.new(name, parent);
    endfunction : new

    virtual function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      uvm_config_db#(string)::set(this, "perf_comp", "perf_report", "uvm_perf.json");
      uvm_config_db#(string)::set(this, "perf_comp", "perf_roi_phase", "main");
      ar_ap     = new("ar_ap", this);
      r_ap      = new("r_ap", this);
      rd_txn    = new("uvm.axi.rd");
      req_sub   = std_perf_subscriber#(axi_item)::type_id::create("req_sub", this);
      rsp_sub   = std_perf_subscriber#(axi_item)::type_id::create("rsp_sub", this);
      perf_comp = std_perf_component::type_id::create("perf_comp", this);
      req_sub.bind_txn(rd_txn, STD_PERF_UVM_START);
      rsp_sub.bind_txn(rd_txn, STD_PERF_UVM_FINISH);
      lat_watch = new("perf_lat_spike", "uvm.axi.rd.lat", "max", STD_GT, 50.0, 0, STD_PERF_ACT_INFO);
    endfunction : build_phase

    virtual function void connect_phase(uvm_phase phase);
      super.connect_phase(phase);
      ar_ap.connect(req_sub.analysis_export);
      r_ap.connect(rsp_sub.analysis_export);
    endfunction : connect_phase

    virtual task main_phase(uvm_phase phase);
      uvm_event spike_ev = uvm_event_pool::get_global("perf_lat_spike");
      phase.raise_objection(this, "std_perf_uvm traffic");
      for (int unsigned i = 0; i < 8; i++) begin
        axi_item req = axi_item::type_id::create($sformatf("req_%0d", i));
        req.id = i % 4;
        ar_ap.write(req);
        #((i == 7) ? 60ns : 10ns);
        r_ap.write(req);
        std_perf::poll();
      end
      if (!spike_ev.is_on()) begin
        `uvm_error("STD_PERF_UVM_TEST", "Expected std_perf_watchdog to trigger global uvm_event perf_lat_spike")
      end
      void'(std_perf::expect_stat("uvm.axi.rd.lat", "count", STD_EQ, 8.0));
      void'(std_perf::expect_stat("uvm.axi.rd.lat", "p99", STD_LE, 65.0));
      phase.drop_objection(this, "std_perf_uvm traffic");
    endtask : main_phase

    virtual function void final_phase(uvm_phase phase);
      uvm_report_server srv = uvm_report_server::get_server();
      super.final_phase(phase);
      if (srv.get_severity_count(UVM_ERROR) == 0 && srv.get_severity_count(UVM_FATAL) == 0) begin
        `uvm_info("STD_PERF_UVM_TEST", "UVM TEST PASSED", UVM_NONE)
      end
    endfunction : final_phase
  endclass : test_std_perf_uvm

  initial begin
    run_test("test_std_perf_uvm");
  end
endmodule : tb_top
