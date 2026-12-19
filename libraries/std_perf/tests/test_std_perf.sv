//------------------------------------------------------------------------------
//
// FILE: test_std_perf.sv
//
// std_perf unit testbench — Standalone verification harness for <std_perf>.
//
//------------------------------------------------------------------------------

//------------------------------------------------------------------------------
// Self-checking test for std_perf:
//   1. Unit checks of hist, rate, span, gauge, bins, ROI, DPI span_batch bounds.
//   2. Dynamic heap registry scaling test (>5,000 distinct {k=v} tagged children).
//   3. Dedicated warm mid-test !rst_n reset test on FIFO, AXI4 RD, AXI4 WR, and
//      Arbiter probes proving in-flight spans abort cleanly with 0 unmatched errors.
//   4. 20,000-cycle multi-probe simulation verified against independent SV refs.
//------------------------------------------------------------------------------
module test_std_perf;
  timeunit 1ns;
  timeprecision 1ps;

  import std_perf_pkg::*;

  int errors = 0;
  int checks = 0;

  // Function: check
  //
  // Executes `check`.
  function automatic void check(bit cond, string what);
    checks++;
    if (!cond) begin
      errors++;
      $display("FAIL: %s", what);
    end
  endfunction

  // Function: near
  //
  // Executes `near`.
  function automatic bit near(real a, real b, real tol);
    real d = a - b;
    if (d < 0.0) begin
      d = -d;
    end
    return d <= tol;
  endfunction

  // Function: exact_pct
  //
  // Executes `exact_pct`.
  function automatic real exact_pct(longint s[$], real p);
    int k = int'((longint'($rtoi(p * 1000.0 + 0.5)) * longint'(s.size()) + 99999) / 100000);
    if (k < 1) begin
      k = 1;
    end
    if (k > s.size()) begin
      k = s.size();
    end
    return real'(s[k - 1]);
  endfunction

  // ---------------------------------------------------------------------------
  // 1. Core Metric Unit Tests + DPI Batch Bounds Check
  // ---------------------------------------------------------------------------
  task automatic test_hist();
    std_perf_hist h  = new("unit.hist");
    std_perf_hist h2 = new("unit.hist2");
    longint v[$];
    real e;
    real g;
    for (int i = 0; i < 20000; i++) begin
      longint x = longint'($urandom_range(0, 1000000));
      if (i % 4 == 0) begin
        x = longint'($urandom_range(0, 100));
      end
      v.push_back(x);
      h.record(x);
    end
    v.sort();
    check(h.count() == 20000, "hist: count");
    check(near(h.stat("min"), real'(v[0]), 1e-9) && near(h.stat("max"), real'(v[$]), 1e-9), "hist: exact min/max");
    for (int i = 0; i < 4; i++) begin
      real p = (i == 0) ? 50.0 : (i == 1) ? 90.0 : (i == 2) ? 99.0 : 99.9;
      e = exact_pct(v, p);
      g = h.percentile(p);
      check(near(g, e, e * 0.016 + 1.0), $sformatf("hist: p%0g within 1.6%% (exact %0g got %0g)", p, e, g));
    end
    for (int i = 0; i < 100; i++) begin
      h2.record(i);
    end
    check(near(h2.percentile(50.0), 49.0, 1e-9) && near(h2.percentile(99.0), 98.0, 1e-9), "hist: exact small values");
    h2.record_n(1000, 100);
    check(h2.count() == 200 && near(h2.percentile(75.0), 1000.0, 16.0), "hist: record_n weight");
    h2.merge(h);
    check(h2.count() == 20200, "hist: merge count");
  endtask

  // Task: test_rate
  //
  // Executes `test_rate`.
  task automatic test_rate();
    std_perf_rate r = new("unit.rate", 100, 1);
    for (longint t = 0; t < 1050; t++) begin
      r.add(((t / 100) % 2 == 0) ? 1.0 : 0.0, t);
    end
    std_perf_finalize();
    check(near(r.stat("total"), 550.0, 1e-9), $sformatf("rate: total (got %0g)", r.stat("total")));
    check(near(r.stat("peak"), 100.0, 1e-9) && near(r.stat("min"), 0.0, 1e-9), "rate: peak/min windows");
    check(near(r.stat("windows"), 10.5, 1e-9), "rate: partial window counted as fraction");
    check(near(r.per_tick(), 550.0 / 1050.0, 1e-9), "rate: per_tick");
    check(near(r.series(0), 100.0, 1e-9) && near(r.series(1), 0.0, 1e-9), "rate: series");
  endtask

  // Task: test_span_and_batch_bounds
  //
  // Executes `test_span_and_batch_bounds`.
  task automatic test_span_and_batch_bounds();
    std_perf_span s  = new("unit.span");
    std_perf_span sb = new("unit.span_batch");
    byte    ops[4];
    longint keys[4];
    longint ts[4];
    int     rc;

    s.begin_span(1, 0);
    s.begin_span(2, 1);
    s.begin_span(1, 2);
    check(s.outstanding() == 3 && s.open_for(1) == 2, "span: outstanding/open_for");
    check(s.oldest_age(10) == 10, "span: oldest_age");
    check(s.end_span(2, 5) == 4, "span: key 2 latency");
    check(s.end_span(1, 6) == 6, "span: key 1 FIFO head first");
    check(s.end_span(1, 8) == 6, "span: key 1 second");
    check(s.end_span(3, 9) == -1, "span: unmatched end returns -1");
    check(near(s.stat("reorders"), 1.0, 1e-9) && near(s.stat("unmatched"), 1.0, 1e-9), "span: reorders + unmatched");
    check(near(s.stat("outstanding_max"), 3.0, 1e-9) && s.outstanding() == 0, "span: outstanding max");
    check(near(s.stat("outstanding_mean"), 16.0 / 9.0, 1e-9),
          $sformatf("span: time-weighted outstanding (got %0g)", s.stat("outstanding_mean")));

    // Cancel increments aborted cleanly
    s.begin_span(77, 10);
    check(s.cancel(77, 12), "span: cancel open key");
    check(near(s.stat("aborted"), 1.0, 1e-9), "span: aborted incremented");

    // DPI open-array bounds check in std_perf_span_batch (op 1 = begin, 0 = end)
    ops[0] = 8'd1; keys[0] = 10; ts[0] = 100;
    ops[1] = 8'd0; keys[1] = 10; ts[1] = 115;
    ops[2] = 8'd1; keys[2] = 11; ts[2] = 120;
    ops[3] = 8'd0; keys[3] = 11; ts[3] = 145;
    rc = std_perf_span_batch(sb.handle(), ops, keys, ts, 4);
    check(rc == 0 && longint'(sb.stat("count")) == 2 && near(sb.stat("mean"), 20.0, 1e-9),
          "span_batch: valid batch of 4 events");
    rc = std_perf_span_batch(sb.handle(), ops, keys, ts, -1);
    check(rc != 0, "span_batch: negative n rejected safely");
    rc = std_perf_span_batch(sb.handle(), ops, keys, ts, 5);
    check(rc != 0, "span_batch: n > svSize(ops) rejected safely without OOB read");
  endtask

  // Task: test_gauge_bins_roi
  //
  // Executes `test_gauge_bins_roi`.
  task automatic test_gauge_bins_roi();
    std_perf_gauge g = new("unit.gauge");
    std_perf_bins  b = new("unit.bins", "a, b,c");
    std_perf_hist  h = new("unit.roi");
    g.set(0, 0);
    g.set(4, 10);
    g.set(1, 30);
    g.set(1, 40);
    check(near(g.stat("mean"), (0 * 10 + 4 * 20 + 1 * 10) / 40.0, 1e-9), "gauge: time-weighted mean");
    check(near(g.stat("max"), 4.0, 1e-9) && near(g.stat("p50"), 1.0, 1e-9) && near(g.stat("p75"), 4.0, 1e-9),
          "gauge: max and level percentile by time");
    b.inc(0);
    b.inc(1);
    b.inc(1);
    b.add(2, 5);
    std_perf_msg::catch_errors(1);
    b.inc(7);
    check(std_perf_msg::was_caught("bin index"), "[bins.index] bins: out-of-range index caught");
    std_perf_msg::catch_errors(0);
    check(b.count("b") == 2 && b.count("c") == 5 && near(b.stat("total"), 8.0, 1e-9), "bins: counts");
    check(near(b.frac("c"), 5.0 / 8.0, 1e-9), "bins: fraction");
    check(b.names.size() == 3, "bins: SV name list");
    std_perf::roi(0);
    h.record(1000);
    std_perf::roi(1);
    h.record(5);
    check(h.count() == 1 && near(h.stat("max"), 5.0, 1e-9), "roi: values outside region dropped");
    check(std_perf::has("unit.gauge") && !std_perf::has("no.such"), "registry: lookup by name");
    check(std_perf::get("unit.span", "p50") > 0.0, "registry: stat by name");
  endtask

  // ---------------------------------------------------------------------------
  // 2. Dynamic Registry + Lazy Heap Histogram Scaling (>5,000 {k=v} Tags)
  // ---------------------------------------------------------------------------
  task automatic test_many_tags_5000();
    std_perf_hist parent = new("scale.lat");
    std_perf_hist kid_last;
    std_perf_set_max_label_sets(8192);
    for (int i = 0; i < 5200; i++) begin
      std_perf_hist kid = parent.by($sformatf("tag=%0d", i));
      kid.record(longint'((i % 64) + 1));
      if (i == 5199) begin
        kid_last = kid;
      end
    end
    check(parent.n_children() == 5200,
          $sformatf("scale: 5200 tagged children past old 4096 limit (got %0d)", parent.n_children()));
    check(parent.count() == 5200, $sformatf("scale: parent rollup count == 5200 (got %0d)", parent.count()));
    check(kid_last != null && kid_last.count() == 1, "scale: tag=5199 child recorded");
    check(std_perf::has("scale.lat{tag=5199}"), "scale: O(1) hash lookup above 5000 metrics");
  endtask

  // ---------------------------------------------------------------------------
  // 3. Warm Mid-Test !rst_n Reset Verification Harness (CRITICAL-4 Bug Fix)
  // ---------------------------------------------------------------------------
  logic       clk = 1'b0;
  always #5 clk = ~clk;

  logic       wrst_n = 1'b0;
  logic       w_f_push = 1'b0;
  logic       w_f_pop  = 1'b0;
  logic       w_f_full;
  logic       w_f_empty;
  logic [3:0] w_f_cnt;
  logic [7:0] w_f_wd = 8'hA5;
  logic [7:0] w_f_rd;

  toy_fifo #(.W(8), .DEPTH(8)) u_wrst_fifo (
    .clk   (clk),
    .rst_n (wrst_n),
    .push  (w_f_push),
    .pop   (w_f_pop),
    .wdata (w_f_wd),
    .rdata (w_f_rd),
    .full  (w_f_full),
    .empty (w_f_empty),
    .count (w_f_cnt)
  );
  std_perf_fifo_probe #(.NAME("wrst.fifo"), .DEPTH(8)) u_wrst_fifo_p (
    .clk   (clk),
    .rst_n (wrst_n),
    .push  (w_f_push),
    .pop   (w_f_pop),
    .count (w_f_cnt)
  );

  logic       w_arvalid = 1'b0;
  logic       w_arready = 1'b1;
  logic [1:0] w_arid    = 2'd0;
  logic [7:0] w_arlen   = 8'd0;
  logic       w_rvalid  = 1'b0;
  logic       w_rready  = 1'b1;
  logic [1:0] w_rid     = 2'd0;
  logic       w_rlast   = 1'b0;

  std_perf_axi_rd_probe #(.NAME("wrst.axi"), .IDW(2), .DW(64), .WINDOW(100)) u_wrst_rd_p (
    .clk     (clk),
    .rst_n   (wrst_n),
    .arvalid (w_arvalid),
    .arready (w_arready),
    .arid    (w_arid),
    .arlen   (w_arlen),
    .rvalid  (w_rvalid),
    .rready  (w_rready),
    .rid     (w_rid),
    .rlast   (w_rlast)
  );

  logic       w_awvalid = 1'b0;
  logic       w_awready = 1'b1;
  logic [1:0] w_awid    = 2'd0;
  logic [7:0] w_awlen   = 8'd0;
  logic       w_wvalid  = 1'b0;
  logic       w_wready  = 1'b1;
  logic [7:0] w_wstrb   = 8'hFF;
  logic       w_bvalid  = 1'b0;
  logic       w_bready  = 1'b1;
  logic [1:0] w_bid     = 2'd0;

  std_perf_axi_wr_probe #(.NAME("wrst.axi"), .IDW(2), .DW(64), .WINDOW(100)) u_wrst_wr_p (
    .clk     (clk),
    .rst_n   (wrst_n),
    .awvalid (w_awvalid),
    .awready (w_awready),
    .awid    (w_awid),
    .awlen   (w_awlen),
    .wvalid  (w_wvalid),
    .wready  (w_wready),
    .wstrb   (w_wstrb),
    .bvalid  (w_bvalid),
    .bready  (w_bready),
    .bid     (w_bid)
  );

  logic [3:0] w_arb_req = 4'b0000;
  logic [3:0] w_arb_gnt = 4'b0000;
  std_perf_arb_probe #(.NAME("wrst.arb"), .N(4)) u_wrst_arb_p (
    .clk   (clk),
    .rst_n (wrst_n),
    .req   (w_arb_req),
    .gnt   (w_arb_gnt)
  );

  // Task: test_warm_reset_probes
  //
  // Executes `test_warm_reset_probes`.
  task automatic test_warm_reset_probes();
    std_perf::roi(1);
    repeat (2) @(posedge clk);
    @(negedge clk);
    wrst_n = 1'b1;

    // Issue 3 FIFO pushes (staying open in FIFO across reset)
    repeat (3) begin
      @(negedge clk);
      w_f_push = 1'b1;
      @(posedge clk);
    end
    @(negedge clk);
    w_f_push = 1'b0;

    // Issue 2 AXI RD bursts: ID 0 (2-beat, deliver beat 0 only -> partial in_burst!) and ID 1 (1-beat)
    @(negedge clk);
    w_arvalid = 1'b1; w_arid = 2'd0; w_arlen = 8'd1;
    @(posedge clk);
    @(negedge clk);
    w_arvalid = 1'b1; w_arid = 2'd1; w_arlen = 8'd0;
    @(posedge clk);
    @(negedge clk);
    w_arvalid = 1'b0;
    // First beat of ID 0 arrives (rlast == 0), leaving in_burst[0] == 1 and rd.lat open
    w_rvalid = 1'b1; w_rid = 2'd0; w_rlast = 1'b0;
    @(posedge clk);
    @(negedge clk);
    w_rvalid = 1'b0;

    // Issue 2 AXI WR bursts on ID 0 and ID 2 without B responses, plus ungranted arb reqs
    w_awvalid = 1'b1; w_awid = 2'd0; w_awlen = 8'd0;
    w_arb_req = 4'b0110; w_arb_gnt = 4'b0000;
    @(posedge clk);
    @(negedge clk);
    w_awvalid = 1'b1; w_awid = 2'd2; w_awlen = 8'd0;
    @(posedge clk);
    @(negedge clk);
    w_awvalid = 1'b0;
    repeat (4) @(posedge clk);
    check(u_wrst_arb_p.oldest_wait() >= 4, "warm_reset: arb oldest_wait > 0 before reset");

    // Assert WARM MID-TEST RESET !wrst_n for 5 cycles
    @(negedge clk);
    wrst_n    = 1'b0;
    w_arb_req = 4'b0000;
    repeat (5) @(posedge clk);
    check(u_wrst_arb_p.oldest_wait() == 0, "warm_reset: arb oldest_wait cleared on !rst_n");

    // Deassert wrst_n and run clean post-reset transactions on all 4 probes
    @(negedge clk);
    wrst_n = 1'b1;
    @(posedge clk);

    // Post-reset FIFO push -> wait 3 cycles -> pop (exact 4-cycle sojourn)
    @(negedge clk);
    w_f_push = 1'b1;
    @(posedge clk);
    @(negedge clk);
    w_f_push = 1'b0;
    repeat (3) @(posedge clk);
    @(negedge clk);
    w_f_pop = 1'b1;
    @(posedge clk);
    @(negedge clk);
    w_f_pop = 1'b0;

    // Post-reset AXI RD on ID 0 (proving in_burst[0] was cleared!) and AXI WR on ID 0
    @(negedge clk);
    w_arvalid = 1'b1; w_arid = 2'd0; w_arlen = 8'd0;
    w_awvalid = 1'b1; w_awid = 2'd0; w_awlen = 8'd0;
    w_arb_req = 4'b0010; w_arb_gnt = 4'b0000;
    @(posedge clk);
    @(negedge clk);
    w_arvalid = 1'b0;
    w_awvalid = 1'b0;
    w_wvalid  = 1'b1;
    @(posedge clk);
    @(negedge clk);
    w_wvalid  = 1'b0;
    w_rvalid  = 1'b1; w_rid = 2'd0; w_rlast = 1'b1;
    w_bvalid  = 1'b1; w_bid = 2'd0;
    w_arb_gnt = 4'b0010;
    @(posedge clk);
    @(negedge clk);
    w_rvalid  = 1'b0; w_rlast = 1'b0;
    w_bvalid  = 1'b0;
    w_arb_req = 4'b0000; w_arb_gnt = 4'b0000;
    repeat (2) @(posedge clk);

    std_perf::flush_probes();
    check(near(std_perf::get("wrst.fifo.sojourn", "unmatched"), 0.0, 1e-9), "warm_reset: fifo sojourn 0 unmatched");
    check(std_perf::get("wrst.fifo.sojourn", "aborted") >= 3.0, "warm_reset: fifo aborted pre-reset entries");
    check(near(std_perf::get("wrst.fifo.sojourn", "count"), 1.0, 1e-9) &&
          near(std_perf::get("wrst.fifo.sojourn", "mean"), 4.0, 1e-9),
          "warm_reset: post-reset fifo sojourn exact (4 cycles)");
    check(near(std_perf::get("wrst.axi.rd.lat", "unmatched"), 0.0, 1e-9) &&
          near(std_perf::get("wrst.axi.rd.first", "unmatched"), 0.0, 1e-9),
          "warm_reset: axi rd lat & first 0 unmatched");
    check(std_perf::get("wrst.axi.rd.lat", "aborted") >= 2.0 &&
          std_perf::get("wrst.axi.rd.first", "aborted") >= 1.0,
          "warm_reset: axi rd aborted pre-reset bursts");
    check(near(std_perf::get("wrst.axi.rd.first", "count"), 2.0, 1e-9) &&
          near(std_perf::get("wrst.axi.rd.lat", "count"), 1.0, 1e-9) &&
          near(std_perf::get("wrst.axi.rd.lat", "mean"), 2.0, 1e-9),
          "warm_reset: axi rd in_burst cleared and post-reset latency exact");
    check(near(std_perf::get("wrst.axi.wr.lat", "unmatched"), 0.0, 1e-9) &&
          std_perf::get("wrst.axi.wr.lat", "aborted") >= 2.0 &&
          near(std_perf::get("wrst.axi.wr.lat", "mean"), 2.0, 1e-9),
          "warm_reset: axi wr 0 unmatched, 2 aborted, post-reset latency exact");
    check(near(std_perf::get("wrst.arb.wait", "max"), 2.0, 1e-9),
          "warm_reset: arb wait did not leak pre-reset timestamp");

    // Park warm-reset harness idle while main 20k simulation runs
    wrst_n = 1'b0;
  endtask

  // ---------------------------------------------------------------------------
  // 4. 20,000-Cycle Multi-Probe Simulation vs Independent SV Reference
  // ---------------------------------------------------------------------------
  localparam int IDW    = 2;
  localparam int NCYC   = 20000;
  localparam int WARMUP = 500;

  logic   rst_n = 1'b0;
  longint tcyc  = 0;

  logic       push;
  logic       pop;
  logic       full;
  logic       empty;
  logic [3:0] count;
  logic [7:0] wdata = 8'd0;
  logic [7:0] rdata;
  bit         push_want;
  bit         pop_want;
  assign push = push_want && !full;
  assign pop  = pop_want && !empty;

  toy_fifo #(.W(8), .DEPTH(8)) u_fifo (
    .clk   (clk),
    .rst_n (rst_n),
    .push  (push),
    .pop   (pop),
    .wdata (wdata),
    .rdata (rdata),
    .full  (full),
    .empty (empty),
    .count (count)
  );
  std_perf_fifo_probe #(.NAME("tb.fifo"), .DEPTH(8)) u_fifo_probe (
    .clk   (clk),
    .rst_n (rst_n),
    .push  (push),
    .pop   (pop),
    .count (count)
  );
  std_perf_hs_probe #(.NAME("tb.fifo.in"), .BYTES(1), .WINDOW(100)) u_hs_probe (
    .clk   (clk),
    .rst_n (rst_n),
    .valid (push_want),
    .ready (!full)
  );

  logic           arvalid;
  logic           arready;
  logic           rvalid;
  logic           rready;
  logic           rlast;
  logic [IDW-1:0] arid;
  logic [IDW-1:0] rid;
  logic [7:0]     arlen;
  std_perf_axi_rd_probe #(.NAME("tb.axi"), .IDW(IDW), .DW(64), .WINDOW(500)) u_axi_probe (
    .clk     (clk),
    .rst_n   (rst_n),
    .arvalid (arvalid),
    .arready (arready),
    .arid    (arid),
    .arlen   (arlen),
    .rvalid  (rvalid),
    .rready  (rready),
    .rid     (rid),
    .rlast   (rlast)
  );

  typedef struct {
    logic [IDW-1:0] id;
    int             beats;
    longint         ready_at;
  } rd_req_t;

  rd_req_t        pend[$];
  longint         id_ready[1 << IDW];
  int             beat_left;
  int             lat_max = 40;
  logic [IDW-1:0] cur_id;
  bit             busy;

  logic [3:0] req_rr;
  logic [3:0] req_fp;
  logic [3:0] gnt_rr;
  logic [3:0] gnt_fp;
  toy_arb #(.N(4), .RR(1)) u_rr (.clk(clk), .rst_n(rst_n), .req(req_rr), .gnt(gnt_rr));
  toy_arb #(.N(4), .RR(0)) u_fp (.clk(clk), .rst_n(rst_n), .req(req_fp), .gnt(gnt_fp));
  std_perf_arb_probe #(.NAME("tb.arb_rr"), .N(4)) u_rr_probe (.clk(clk), .rst_n(rst_n), .req(req_rr), .gnt(gnt_rr));
  std_perf_arb_probe #(.NAME("tb.arb_fp"), .N(4)) u_fp_probe (.clk(clk), .rst_n(rst_n), .req(req_fp), .gnt(gnt_fp));

  logic [1:0] slot;
  std_perf_class_probe #(.NAME("tb.core"), .NAMES("retiring,frontend,backend,bad_spec"), .IW(2)) u_td (
    .clk   (clk),
    .rst_n (rst_n),
    .en    (1'b1),
    .idx   (slot)
  );

  logic periodic;
  assign periodic = (tcyc[3:0] < 4'd4);
  std_perf_class_probe #(.NAME("tb.periodic"), .NAMES("idle,busy"), .IW(1)) u_per (
    .clk   (clk),
    .rst_n (rst_n),
    .en    (1'b1),
    .idx   (periodic)
  );

  // Class-level bandwidth series + counter + ratio so sample_dashboard.html displays sparklines & ratios
  std_perf_rate    m_noc_bw;
  std_perf_counter m_axi_beats;
  std_perf_ratio   m_fifo_accept_ratio;

  longint ref_push_t[$];
  longint ref_soj[$];
  longint ref_ar_t[1 << IDW][$];
  longint ref_lat[$];
  longint ref_occ_area;
  longint ref_occ_ticks;
  longint ref_hs[4];
  longint ref_rd_bytes;
  longint ref_out;
  longint ref_out_max;
  longint ref_slots[4];

  always @(posedge clk) begin
    if (rst_n) begin
      if (tcyc >= WARMUP) begin
        ref_occ_area += longint'(count);
        ref_occ_ticks++;
      end
      if (pop) begin
        automatic longint t0 = ref_push_t.pop_front();
        if (t0 >= WARMUP) begin
          ref_soj.push_back(tcyc - t0);
        end
      end
      if (push) begin
        ref_push_t.push_back(tcyc);
      end
      if (tcyc >= WARMUP) begin
        ref_hs[push_want ? (!full ? 1 : 2) : (!full ? 3 : 0)]++;
      end
      if (rvalid && rready) begin
        if (tcyc >= WARMUP) begin
          ref_rd_bytes += 8;
          m_noc_bw.add(8.0, tcyc - WARMUP);
          m_axi_beats.add(1);
        end
        if (rlast) begin
          automatic longint t0 = ref_ar_t[rid].pop_front();
          if (t0 >= WARMUP) begin
            ref_lat.push_back(tcyc - t0);
          end
          ref_out--;
        end
      end else if (tcyc >= WARMUP) begin
        m_noc_bw.add(0.0, tcyc - WARMUP);
      end
      if (arvalid && arready) begin
        ref_ar_t[arid].push_back(tcyc);
        ref_out++;
        if (ref_out > ref_out_max && tcyc >= WARMUP) begin
          ref_out_max = ref_out;
        end
      end
      if (tcyc >= WARMUP) begin
        ref_slots[slot]++;
      end
      tcyc++;
    end
  end

  always @(posedge clk) begin
    if (!rst_n) begin
      push_want <= 1'b0;
      pop_want  <= 1'b0;
      arvalid   <= 1'b0;
      arready   <= 1'b0;
      rvalid    <= 1'b0;
      rlast     <= 1'b0;
      rready    <= 1'b0;
      req_rr    <= '0;
      req_fp    <= '0;
      slot      <= '0;
    end else begin
      push_want <= ($urandom_range(0, 99) < 55);
      pop_want  <= ($urandom_range(0, 99) < 50);
      wdata     <= wdata + 8'd1;
      for (int i = 0; i < 4; i++) begin
        automatic bit nr = bit'($urandom_range(0, 1));
        req_rr[i] <= (req_rr[i] && !gnt_rr[i]) || (!req_rr[i] && nr);
        req_fp[i] <= (req_fp[i] && !gnt_fp[i]) || (!req_fp[i] && nr);
      end
      slot <= ($urandom_range(0, 9) < 6) ? 2'd0 : 2'($urandom_range(1, 3));
      if (arvalid && arready) begin
        rd_req_t q;
        q.id       = arid;
        q.beats    = int'(arlen) + 1;
        q.ready_at = tcyc + longint'($urandom_range(4, lat_max));
        if (q.ready_at <= id_ready[arid]) begin
          q.ready_at = id_ready[arid] + 1;
        end
        id_ready[arid] = q.ready_at;
        pend.push_back(q);
      end
      if (!arvalid || arready) begin
        arvalid <= ($urandom_range(0, 99) < 30);
        arid    <= IDW'($urandom_range(0, (1 << IDW) - 1));
        arlen   <= 8'($urandom_range(0, 3));
      end
      arready <= (pend.size() < 8) && ($urandom_range(0, 99) < 70);
      rready  <= ($urandom_range(0, 99) < 80);
      if (rvalid && rready) begin
        beat_left--;
        if (beat_left == 0) begin
          busy   = 1'b0;
          rvalid <= 1'b0;
          rlast  <= 1'b0;
        end else begin
          rlast <= (beat_left == 1);
        end
      end
      if (!busy) begin
        automatic int pick = -1;
        foreach (pend[i]) begin
          if (pend[i].ready_at <= tcyc && (pick < 0 || pend[i].ready_at < pend[pick].ready_at)) begin
            pick = i;
          end
        end
        if (pick >= 0) begin
          busy      = 1'b1;
          cur_id    = pend[pick].id;
          beat_left = pend[pick].beats;
          pend.delete(pick);
          rvalid <= 1'b1;
          rid    <= cur_id;
          rlast  <= (beat_left == 1);
        end
      end
    end
  end

  // Task: check_sim
  //
  // Executes `check_sim`.
  task automatic check_sim();
    real m;
    longint n = 0;
    ref_soj.sort();
    m = 0.0;
    foreach (ref_soj[i]) begin
      m += real'(ref_soj[i]);
    end
    m /= real'(ref_soj.size());
    check(near(std_perf::get("tb.fifo.sojourn", "count"), real'(ref_soj.size()), 1e-9), "fifo: sojourn count");
    check(near(std_perf::get("tb.fifo.sojourn", "mean"), m, 1e-6), $sformatf("fifo: sojourn mean %0g", m));
    check(near(std_perf::get("tb.fifo.sojourn", "p99"), exact_pct(ref_soj, 99.0), 1e-9), "fifo: sojourn p99 exact");
    check(near(std_perf::get("tb.fifo.occupancy", "mean"), real'(ref_occ_area) / real'(ref_occ_ticks), 0.01),
          "fifo: occupancy mean");
    check(near(std_perf::get("tb.fifo.sojourn", "littles_ratio"), 1.0, 0.05), "fifo: Little's law L = lambda*W");

    check(near(std_perf::get("tb.fifo.in.cycles", "xfer"), real'(ref_hs[1]), 1e-9) &&
          near(std_perf::get("tb.fifo.in.cycles", "stall"), real'(ref_hs[2]), 1e-9) &&
          near(std_perf::get("tb.fifo.in.cycles", "starve"), real'(ref_hs[3]), 1e-9) &&
          near(std_perf::get("tb.fifo.in.cycles", "idle"), real'(ref_hs[0]), 1e-9),
          "hs: idle/xfer/stall/starve exact");
    check(near(std_perf::get("tb.fifo.in.bytes", "total"), real'(ref_hs[1]), 1e-9), "hs: bytes == transfers");

    ref_lat.sort();
    m = 0.0;
    foreach (ref_lat[i]) begin
      m += real'(ref_lat[i]);
    end
    m /= real'(ref_lat.size());
    check(near(std_perf::get("tb.axi.rd.lat", "count"), real'(ref_lat.size()), 1e-9), "axi: completed bursts");
    check(near(std_perf::get("tb.axi.rd.lat", "mean"), m, 1e-6), "axi: mean latency");
    check(near(std_perf::get("tb.axi.rd.lat", "p50"), exact_pct(ref_lat, 50.0), 1e-9) &&
          near(std_perf::get("tb.axi.rd.lat", "p99"), exact_pct(ref_lat, 99.0), 1e-9) &&
          near(std_perf::get("tb.axi.rd.lat", "max"), real'(ref_lat[$]), 1e-9),
          "axi: p50/p99/max exact");
    check(std_perf::get("tb.axi.rd.lat", "reorders") > 0.0, "axi: cross-id reordering observed");
    check(near(std_perf::get("tb.axi.rd.lat", "unmatched"), 0.0, 1e-9), "axi: no unmatched responses");
    check(near(std_perf::get("tb.axi.rd.lat", "outstanding_max"), real'(ref_out_max), 1e-9), "axi: max outstanding");
    check(near(std_perf::get("tb.axi.rd.bytes", "total"), real'(ref_rd_bytes), 1e-9), "axi: bytes read");
    check(near(std_perf::get("tb.axi.rd.lat", "littles_ratio"), 1.0, 0.05), "axi: Little's law consistency");
    check(near(std_perf::get("tb.axi.rd.cycles", "total"), real'(NCYC - WARMUP), 1e-9), "axi: every cycle classified");
    check(std_perf::get("tb.axi.rd.first", "mean") < std_perf::get("tb.axi.rd.lat", "mean"),
          "axi: first beat earlier than last beat");

    check(u_rr_probe.fairness() > 0.95, $sformatf("arb: RR fairness %0g", u_rr_probe.fairness()));
    check(u_fp_probe.fairness() < u_rr_probe.fairness() - 0.05, "arb: FP fairness < RR");
    check(std_perf::get("tb.arb_fp.wait", "p99") > std_perf::get("tb.arb_rr.wait", "p99"),
          "arb: tail wait worse under fixed priority");
    check(std_perf::get("tb.arb_rr.wait", "max") <= 3.0, "arb: RR bounded wait (N-1 cycles)");

    for (int i = 0; i < 4; i++) begin
      if (longint'(std_perf::get("tb.core.class", u_td.names[i])) == ref_slots[i]) begin
        n++;
      end
    end
    check(n == 4, "class: top-down slot counts exact");
    check(near(std_perf::get("tb.periodic.class", "frac.busy"), 0.25, 0.001), "class: periodic signal 25% busy");
  endtask

  // Task: test_budgets
  //
  // Executes `test_budgets`.
  task automatic test_budgets();
    int fd;
    int nchk;
    fd = $fopen("budget.txt", "w");
    $fdisplay(fd, "# metric            stat        op  limit");
    $fdisplay(fd, "tb.axi.rd.lat       p99         <=  200");
    $fdisplay(fd, "tb.axi.rd.bytes     per_tick    >=  0.5");
    $fdisplay(fd, "tb.fifo.occupancy   max         <=  8");
    $fdisplay(fd, "tb.arb_fp.wait      max         <=  1");
    $fdisplay(fd, "other.block.lat     p99         <=  10");
    $fclose(fd);
    std_perf::budget_warn_only = 1'b1;
    nchk = std_perf::check_budget_file("budget.txt");
    std_perf::budget_warn_only = 1'b0;
    check(nchk == 4, $sformatf("budget: 4 checks run, absent metric skipped (got %0d)", nchk));
    check(std_perf::n_budget_pass == 3 && std_perf::n_budget_fail == 1, "budget: 3 pass, 1 deliberate fail");
  endtask

  initial begin
    std_perf_region reg_a;
    std_perf_region reg_b;
    void'($value$plusargs("LAT_MAX=%d", lat_max));

    m_noc_bw            = new("tb.noc.rd_series", 500, 1);
    void'(m_noc_bw.set_capacity(8.0));
    m_axi_beats         = new("tb.axi.rd.beat_cnt");
    m_fifo_accept_ratio = new("tb.fifo.in.accept_ratio", "tb.fifo.in.cycles", "xfer", "tb.fifo.in.cycles", "total");

    test_hist();
    test_rate();
    test_span_and_batch_bounds();
    test_gauge_bins_roi();
    test_many_tags_5000();
    test_warm_reset_probes();

    std_perf::trace_open("std_perf_trace.json", "tb.*", 200000);
    std_perf::roi(0);
    repeat (3) @(posedge clk);
    rst_n = 1'b1;
    wait (tcyc == WARMUP);
    @(negedge clk);
    std_perf::roi(1);
    std_perf::trace_mark("roi_start", WARMUP);

    reg_a = new("phase_early", WARMUP);
    wait (tcyc == 10000);
    @(negedge clk);
    std_perf::flush_probes();
    reg_a.close(10000);

    reg_b = new("phase_late", 10000);
    wait (tcyc == NCYC);
    @(negedge clk);
    std_perf::flush_probes();
    reg_b.close(NCYC);

    std_perf_finalize();
    check_sim();
    test_budgets();
    $display("trace events: %0d", std_perf::trace_close());
    std_perf::report("", "tb.*");
    std_perf::report("std_perf.json", "tb.*");
    $display("%0d/%0d checks passed", checks - errors, checks);
    if (errors != 0) begin
      $fatal(1, "std_perf self-test FAILED (%0d errors)", errors);
    end
    $finish;
  end
endmodule : test_std_perf
