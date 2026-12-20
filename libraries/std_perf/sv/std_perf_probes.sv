//------------------------------------------------------------------------------
// File: std_perf_probes.sv
//
// Passive bindable RTL performance probes for valid/ready handshakes, FIFOs,
// AXI4 Read/Write channels, N-way arbiters, cycle-slot classifiers, and the
// reference clock timebase.
//
// CONTRACT:
//   * [probe.passive] Probes observe input signals only and never drive any
//     design net. Defining ~+define+STD_PERF_OFF~ compiles probe bodies out
//     completely.
//   * [probe.flush] <std_perf::flush_probes> and <std_perf::finish> push inline
//     per-cycle counters to the C core idempotently.
//   * [probe.clear] <std_perf::reset_all> and <std_perf::start_measuring> drop
//     both C-side statistics and SV-side inline probe accumulators.
//   * [probe.reset] Warm mid-simulation ~!rst_n~ assertions flush pre-reset
//     occupancy durations, reset FIFO gauge levels to ~0~, clear internal burst
//     and arbiter wait state, and abort all open in-flight spans via
//     ~abort_all~ so warm resets never produce false latencies or ~unmatched~
//     errors.
//------------------------------------------------------------------------------
`ifndef STD_PERF_PROBES_SV
`define STD_PERF_PROBES_SV

//------------------------------------------------------------------------------
// Package: std_perf_probe_pkg
//
// Internal setup and scaling helpers shared across passive probes in
// <std_perf_probes.sv>.
//------------------------------------------------------------------------------
package std_perf_probe_pkg;
  timeunit 1ns;
  timeprecision 1ps;

  import std_perf_pkg::*;

  //----------------------------------------------------------------------------
  // Function: scaled
  //
  // Scale sampled bin count ~c~ (~nsamp~ samples) back to ~total~ cycles,
  // assigning rounding remainder to the ~last~ bin so bins sum to ~total~.
  //----------------------------------------------------------------------------
  function automatic longint scaled(longint c, longint total, longint nsamp, bit last, longint acc);
    longint v;
    if (nsamp == 0) begin
      return 0;
    end
    v = last ? (total - acc) : longint'((real'(c) * real'(total)) / real'(nsamp));
    return (v < 0) ? 0 : v;
  endfunction : scaled

  //----------------------------------------------------------------------------
  // Function: mk_bins
  //
  // Allocate C bins metric ~name~ with ~csv~ bin labels, reporting any error.
  //----------------------------------------------------------------------------
  function automatic chandle mk_bins(string name, string csv);
    chandle h = std_perf_bins_new(name, csv);
    if (h == null) begin
      std_perf_msg::error("STD_PERF", dv_dpi_last_error());
    end
    return h;
  endfunction : mk_bins

  //----------------------------------------------------------------------------
  // Function: mk_rate
  //
  // Allocate C rate metric ~name~ with tumbling window ~win~ ticks.
  //----------------------------------------------------------------------------
  function automatic chandle mk_rate(string name, longint win);
    chandle h = std_perf_rate_new(name, win, 0);
    if (h == null) begin
      std_perf_msg::error("STD_PERF", dv_dpi_last_error());
    end
    return h;
  endfunction : mk_rate

  //----------------------------------------------------------------------------
  // Function: mk_span
  //
  // Allocate C span metric ~name~ weighted by span sampling factor ~n~.
  //----------------------------------------------------------------------------
  function automatic chandle mk_span(string name, int n);
    chandle h = std_perf_span_new(name);
    if (h == null) begin
      std_perf_msg::error("STD_PERF", dv_dpi_last_error());
    end else begin
      void'(std_perf_span_weight(h, n));
    end
    return h;
  endfunction : mk_span

  //----------------------------------------------------------------------------
  // Function: span_n
  //
  // Return active span sampling factor (~1~ when ~level >= 3~, else ~span_sample~).
  //----------------------------------------------------------------------------
  function automatic int span_n();
    return (std_perf_cfg::level >= 3) ? 1 : std_perf_cfg::span_sample;
  endfunction : span_n

  //----------------------------------------------------------------------------
  // Function: first_gap
  //
  // Return randomized cycle gap to the first sampled cycle.
  //----------------------------------------------------------------------------
  function automatic int first_gap();
    return std_perf_cfg::next_gap();
  endfunction : first_gap

endpackage : std_perf_probe_pkg

//------------------------------------------------------------------------------
// MODULE: std_perf_hs_probe
//
// Passive valid/ready handshake probe classifying cycles into
// ~idle,xfer,stall,starve~, measuring transfer bandwidth (~<NAME>.bytes~), and
// recording back-to-back burst run lengths (~<NAME>.run~).
//
// CONTRACT:
//   * Records ~<NAME>.cycles~ bins (~idle,xfer,stall,starve~), ~<NAME>.bytes~
//     rate (~BYTES~ per ~valid && ready~), and ~<NAME>.run~ histogram.
//   * Warm ~!rst_n~ flushes any active burst run and resets ~run~ to ~0~.
//------------------------------------------------------------------------------
//----------------------------------------------------------------------------
// Module: std_perf_hs_probe
//
// Baseline module `std_perf_hs_probe` for std_perf passive probes.
//----------------------------------------------------------------------------
module std_perf_hs_probe #(
  parameter string NAME   = "",
  parameter int    BYTES  = 1,
  parameter int    WINDOW = 100
) (
  input logic clk,
  input logic rst_n,
  input logic valid,
  input logic ready
);
  timeunit 1ns;
  timeprecision 1ps;

`ifndef STD_PERF_OFF
  import std_perf_pkg::*;
  import std_perf_probe_pkg::*;

  string  prefix;
  bit     act;
  bit     do_cls;
  bit     do_bw;
  bit     do_run;
  bit     in_reset = 1'b1;
  chandle cls_ch;
  chandle bw_ch;
  chandle run_ch;
  int     smp;
  int     gap;
  longint cnt[4];
  longint total;
  longint nsamp;
  longint cyc;
  longint bw_acc;
  longint bw_win;
  longint bw_left;
  longint run;

  initial begin
    prefix = (NAME == "") ? $sformatf("%m") : NAME;
    std_perf_cfg::load();
    smp = std_perf_cfg::sample;
    gap = first_gap();
    do_cls = std_perf_cfg::want({prefix, ".cycles"});
    do_bw  = std_perf_cfg::want({prefix, ".bytes"});
    do_run = std_perf_cfg::want({prefix, ".run"}, 2);
    if (do_cls) begin
      cls_ch = mk_bins({prefix, ".cycles"}, "idle,xfer,stall,starve");
    end
    if (do_bw) begin
      bw_win = (std_perf_cfg::window > 0) ? std_perf_cfg::window : longint'(WINDOW);
      bw_left = bw_win;
      bw_ch = mk_rate({prefix, ".bytes"}, bw_win);
    end
    if (do_run) begin
      run_ch = std_perf_hist_new({prefix, ".run"});
    end
    act = do_cls || do_bw || do_run;
  end

  always @(posedge clk) begin
    if (act) begin
      if (!rst_n) begin
        if (!in_reset) begin
          if (do_run && run > 0) begin
            std_perf_hist_rec(run_ch, run);
          end
          run = 0;
          in_reset = 1'b1;
        end
      end else begin
        in_reset = 1'b0;
        if (std_perf_cfg::roi_on) begin
          if (do_cls) begin
            total++;
            gap--;
            if (gap == 0) begin
              gap = (smp == 1) ? 1 : std_perf_cfg::next_gap();
              nsamp++;
              cnt[valid ? (ready ? 1 : 2) : (ready ? 3 : 0)]++;
            end
          end
          if (do_bw && valid && ready) begin
            bw_acc += BYTES;
          end
        end
        if (do_bw) begin
          bw_left--;
          if (bw_left == 0) begin
            if (std_perf_cfg::roi_on) begin
              std_perf_rate_add(bw_ch, cyc, real'(bw_acc));
            end
            bw_acc = 0;
            bw_left = bw_win;
          end
        end
        if (do_run) begin
          if (valid && ready) begin
            run++;
          end else if (run > 0) begin
            std_perf_hist_rec(run_ch, run);
            run = 0;
          end
        end
        cyc++;
      end
    end
  end

  // Function: do_flush
  //
  // Flush inline handshake counts and partial rate window to the C core.
  function automatic void do_flush();
    if (!act) begin
      return;
    end
    if (do_cls) begin
      automatic longint acc = 0;
      automatic longint v;
      for (int i = 0; i < 4; i++) begin
        v = scaled(cnt[i], total, nsamp, i == 3, acc);
        if (nsamp > 0) begin
          std_perf_bins_add(cls_ch, i, v);
        end
        acc += v;
        cnt[i] = 0;
      end
      total = 0;
      nsamp = 0;
    end
    if (do_bw && bw_left != bw_win && std_perf_cfg::roi_on) begin
      std_perf_rate_add(bw_ch, cyc - 1, real'(bw_acc));
    end
    bw_acc = 0;
  endfunction : do_flush

  // Function: do_clear
  //
  // Clear inline handshake counts without recording them.
  function automatic void do_clear();
    foreach (cnt[i]) begin
      cnt[i] = 0;
    end
    total = 0;
    nsamp = 0;
    bw_acc = 0;
  endfunction : do_clear

  //----------------------------------------------------------------------------
  // Class: std_perf_probe_hook
  //
  // Probe flushable hook bridging std_perf_registry to module counters.
  //----------------------------------------------------------------------------
  class std_perf_probe_hook extends std_perf_flushable;
    // Function: new
    //
    // Construct flushable hook.
    function new();
      super.new();
    endfunction : new

    // Function: flush
    //
    // Flush probe state to C.
    virtual function void flush();
      do_flush();
    endfunction : flush

    // Function: clear
    //
    // Clear inline probe state.
    virtual function void clear();
      do_clear();
    endfunction : clear
  endclass : std_perf_probe_hook

  std_perf_probe_hook m_hook;
  initial begin
    m_hook = new();
    std_perf_registry::add_flushable(m_hook);
  end
`endif

endmodule : std_perf_hs_probe

//------------------------------------------------------------------------------
// MODULE: std_perf_fifo_probe
//
// Passive FIFO probe measuring time-weighted occupancy (~<NAME>.occupancy~),
// ~empty,partial,full~ state distribution (~<NAME>.state~), and push-to-pop
// sojourn latency + Little's Law (~<NAME>.sojourn~).
//
// CONTRACT:
//   * Entries are paired FIFO on key ~0~; ~pop~ is processed before ~push~ on
//     simultaneous push+pop cycles to match synchronous FIFO semantics.
//   * Warm ~!rst_n~ flushes pre-reset occupancy samples, resets ~occupancy~
//     level to ~0~, clears sampling counters, and aborts all in-flight sojourn
//     spans via ~abort_all(cyc)~.
//------------------------------------------------------------------------------
//----------------------------------------------------------------------------
// Module: std_perf_fifo_probe
//
// Baseline module `std_perf_fifo_probe` for std_perf passive probes.
//----------------------------------------------------------------------------
module std_perf_fifo_probe #(
  parameter string NAME  = "",
  parameter int    DEPTH = 16,
  parameter int    CW    = $clog2(DEPTH + 1)
) (
  input logic          clk,
  input logic          rst_n,
  input logic          push,
  input logic          pop,
  input logic [CW-1:0] count
);
  timeunit 1ns;
  timeprecision 1ps;

`ifndef STD_PERF_OFF
  import std_perf_pkg::*;
  import std_perf_probe_pkg::*;

  string         prefix;
  bit            act;
  bit            do_occ;
  bit            do_soj;
  bit            sv_eng;
  bit            in_reset = 1'b1;
  chandle        occ_ch;
  chandle        st_ch;
  chandle        soj_ch;
  std_perf_lspan soj;
  int            smp;
  int            gap;
  int            sn;
  int            bgap = 1;
  int            egap = 1;
  longint        cyc;
  longint        lvl_dur[DEPTH + 1];
  longint        total;
  longint        nsamp;
  longint        nb;
  longint        ne;

  initial begin
    prefix = (NAME == "") ? $sformatf("%m") : NAME;
    std_perf_cfg::load();
    smp = std_perf_cfg::sample;
    gap = first_gap();
    do_occ = std_perf_cfg::want({prefix, ".occupancy"});
    do_soj = std_perf_cfg::want({prefix, ".sojourn"}, 2);
    if (do_occ) begin
      occ_ch = std_perf_gauge_new({prefix, ".occupancy"});
      st_ch  = mk_bins({prefix, ".state"}, "empty,partial,full");
    end
    if (do_soj) begin
      sv_eng = std_perf_cfg::sv_spans && (std_perf_cfg::level < 3);
      sn = sv_eng ? 1 : span_n();
      soj_ch = mk_span({prefix, ".sojourn"}, sn);
      if (sv_eng) begin
        soj = new();
      end
    end
    act = do_occ || do_soj;
  end

  // Function: do_flush_occ
  //
  // Flush accumulated occupancy durations into gauge and state bins.
  function automatic void do_flush_occ();
    if (do_occ && nsamp > 0) begin
      automatic real sc = real'(total) / real'(nsamp);
      automatic longint d;
      automatic longint part = 0;
      for (int l = 0; l <= DEPTH; l++) begin
        d = longint'(real'(lvl_dur[l]) * sc);
        std_perf_gauge_add(occ_ch, l, d);
        if (l == 0) begin
          std_perf_bins_add(st_ch, 0, d);
        end else if (l == DEPTH) begin
          std_perf_bins_add(st_ch, 2, d);
        end else begin
          part += d;
        end
        lvl_dur[l] = 0;
      end
      std_perf_bins_add(st_ch, 1, part);
      total = 0;
      nsamp = 0;
    end
  endfunction : do_flush_occ

  // Function: do_flush
  //
  // Flush occupancy and SV span state to the C core.
  function automatic void do_flush();
    if (!act) begin
      return;
    end
    do_flush_occ();
    if (soj != null) begin
      soj.tick(cyc);
      soj.flush(soj_ch);
    end
  endfunction : do_flush

  // Function: do_clear
  //
  // Clear inline FIFO occupancy and SV span state without recording.
  function automatic void do_clear();
    foreach (lvl_dur[l]) begin
      lvl_dur[l] = 0;
    end
    total = 0;
    nsamp = 0;
    if (soj != null) begin
      soj.clear();
    end
  endfunction : do_clear

  always @(posedge clk) begin
    if (act) begin
      if (!rst_n) begin
        if (!in_reset) begin
          do_flush_occ();
          if (do_occ) begin
            std_perf_gauge_reset_level(occ_ch, cyc);
          end
          if (do_soj) begin
            if (sv_eng) begin
              soj.abort_all(cyc);
              soj.flush(soj_ch);
            end else begin
              void'(std_perf_span_abort_all(soj_ch, cyc));
            end
            nb = 0;
            ne = 0;
            bgap = 1;
            egap = 1;
          end
          in_reset = 1'b1;
        end
      end else begin
        in_reset = 1'b0;
        if (do_occ && std_perf_cfg::roi_on) begin
          total++;
          gap--;
          if (gap == 0) begin
            automatic int idx_lvl = int'({1'b0, count});
            gap = (smp == 1) ? 1 : std_perf_cfg::next_gap();
            nsamp++;
            lvl_dur[(idx_lvl > DEPTH) ? DEPTH : idx_lvl]++;
          end
        end
        if (do_soj) begin
          if (sv_eng) begin
            if (pop && count != '0) begin
              void'(soj.end_span(0, cyc));
            end
            if (push) begin
              soj.begin_span(0, cyc);
            end
          end else begin
            if (pop && count != '0) begin
              if (ne >= nb) begin
                void'(std_perf_span_end(soj_ch, 0, cyc));
              end else begin
                ne++;
                egap--;
                if (egap == 0) begin
                  egap = sn;
                  void'(std_perf_span_end(soj_ch, 0, cyc));
                end
              end
            end
            if (push) begin
              nb++;
              bgap--;
              if (bgap == 0) begin
                bgap = sn;
                void'(std_perf_span_begin(soj_ch, 0, cyc));
              end
            end
          end
        end
        cyc++;
      end
    end
  end

  //----------------------------------------------------------------------------
  // Class: std_perf_probe_hook
  //
  // Probe flushable hook bridging std_perf_registry to module counters.
  //----------------------------------------------------------------------------
  class std_perf_probe_hook extends std_perf_flushable;
    // Function: new
    //
    // Construct flushable hook.
    function new();
      super.new();
    endfunction : new

    // Function: flush
    //
    // Flush probe state to C.
    virtual function void flush();
      do_flush();
    endfunction : flush

    // Function: clear
    //
    // Clear inline probe state.
    virtual function void clear();
      do_clear();
    endfunction : clear
  endclass : std_perf_probe_hook

  std_perf_probe_hook m_hook;
  initial begin
    m_hook = new();
    std_perf_registry::add_flushable(m_hook);
  end
`endif

endmodule : std_perf_fifo_probe

//------------------------------------------------------------------------------
// MODULE: std_perf_axi_rd_probe
//
// Passive AXI4 Read channel performance probe measuring AR-to-last-R latency
// (~<NAME>.rd.lat~), AR-to-first-R latency (~<NAME>.rd.first~), burst length
// (~<NAME>.rd.beats~), byte rate (~<NAME>.rd.bytes~), and R-channel cycle
// attribution (~<NAME>.rd.cycles~: ~beat,stall,lag,addr,idle~).
//
// CONTRACT:
//   * Tracks per-ID FIFO ordering across ~2^IDW~ AXI IDs and counts cross-ID
//     out-of-order completions in ~reorders~.
//   * Warm ~!rst_n~ clears ~outstanding~, ~in_burst~, and per-ID counters, and
//     aborts all open ~rd.lat~ and ~rd.first~ spans via ~abort_all(cyc)~.
//------------------------------------------------------------------------------
//----------------------------------------------------------------------------
// Module: std_perf_axi_rd_probe
//
// Baseline module `std_perf_axi_rd_probe` for std_perf passive probes.
//----------------------------------------------------------------------------
module std_perf_axi_rd_probe #(
  parameter string NAME   = "",
  parameter int    IDW    = 4,
  parameter int    DW     = 64,
  parameter int    WINDOW = 1000
) (
  input logic           clk,
  input logic           rst_n,
  input logic           arvalid,
  input logic           arready,
  input logic [IDW-1:0] arid,
  input logic [7:0]     arlen,
  input logic           rvalid,
  input logic           rready,
  input logic [IDW-1:0] rid,
  input logic           rlast
);
  timeunit 1ns;
  timeprecision 1ps;

`ifndef STD_PERF_OFF
  import std_perf_pkg::*;
  import std_perf_probe_pkg::*;

  localparam int NID = 1 << IDW;

  string         prefix;
  bit            act;
  bit            do_lat;
  bit            do_bw;
  bit            do_cls;
  bit            sv_eng;
  bit            in_reset = 1'b1;
  std_perf_lspan lat;
  std_perf_lspan first;
  chandle        lat_ch;
  chandle        first_ch;
  chandle        blen_ch;
  chandle        bw_ch;
  chandle        cls_ch;
  int            smp;
  int            gap;
  int            sn;
  longint        cnt[5];
  longint        total;
  longint        nsamp;
  longint        cyc;
  longint        outstanding;
  longint        bw_acc;
  longint        bw_win;
  longint        bw_left;
  longint        nb[NID];
  longint        nf[NID];
  longint        ne[NID];
  bit            in_burst[NID];

  initial begin
    prefix = (NAME == "") ? $sformatf("%m") : NAME;
    std_perf_cfg::load();
    smp = std_perf_cfg::sample;
    gap = first_gap();
    do_lat = std_perf_cfg::want({prefix, ".rd.lat"}, 2);
    do_bw  = std_perf_cfg::want({prefix, ".rd.bytes"});
    do_cls = std_perf_cfg::want({prefix, ".rd.cycles"});
    if (do_lat) begin
      sv_eng = std_perf_cfg::sv_spans && (std_perf_cfg::level < 3);
      sn = sv_eng ? 1 : span_n();
      lat_ch   = mk_span({prefix, ".rd.lat"}, sn);
      first_ch = mk_span({prefix, ".rd.first"}, sn);
      blen_ch  = std_perf_hist_new({prefix, ".rd.beats"});
      if (sv_eng) begin
        lat = new();
        first = new();
      end
    end
    if (do_bw) begin
      bw_win = (std_perf_cfg::window > 0) ? std_perf_cfg::window : longint'(WINDOW);
      bw_left = bw_win;
      bw_ch = mk_rate({prefix, ".rd.bytes"}, bw_win);
    end
    if (do_cls) begin
      cls_ch = mk_bins({prefix, ".rd.cycles"}, "beat,stall,lag,addr,idle");
    end
    act = do_lat || do_bw || do_cls;
  end

  always @(posedge clk) begin
    if (act) begin
      if (!rst_n) begin
        if (!in_reset) begin
          outstanding = 0;
          for (int id = 0; id < NID; id++) begin
            in_burst[id] = 1'b0;
            nb[id] = 0;
            nf[id] = 0;
            ne[id] = 0;
          end
          if (do_lat) begin
            if (sv_eng) begin
              lat.abort_all(cyc);
              lat.flush(lat_ch);
              first.abort_all(cyc);
              first.flush(first_ch);
            end else begin
              void'(std_perf_span_abort_all(lat_ch, cyc));
              void'(std_perf_span_abort_all(first_ch, cyc));
            end
          end
          in_reset = 1'b1;
        end
      end else begin
        in_reset = 1'b0;
        if (std_perf_cfg::roi_on) begin
          if (do_cls) begin
            total++;
            gap--;
            if (gap == 0) begin
              gap = (smp == 1) ? 1 : std_perf_cfg::next_gap();
              nsamp++;
              cnt[rvalid ? (rready ? 0 : 1) : ((outstanding > 0) ? 2 : (arvalid ? 3 : 4))]++;
            end
          end
          if (do_bw && rvalid && rready) begin
            bw_acc += DW / 8;
          end
        end
        if (do_bw) begin
          bw_left--;
          if (bw_left == 0) begin
            if (std_perf_cfg::roi_on) begin
              std_perf_rate_add(bw_ch, cyc, real'(bw_acc));
            end
            bw_acc = 0;
            bw_left = bw_win;
          end
        end
        if (rvalid && rready) begin
          if (!in_burst[rid]) begin
            if (do_lat) begin
              if (sv_eng) begin
                void'(first.end_span(longint'(rid), cyc));
              end else begin
                automatic longint nf_cur = nf[rid];
                automatic longint nb_cur = nb[rid];
                if (nf_cur >= nb_cur || (nf_cur % sn) == 0) begin
                  void'(std_perf_span_end(first_ch, longint'(rid), cyc));
                end
                if (nf_cur < nb_cur) begin
                  nf[rid] = nf_cur + 1;
                end
              end
            end
            in_burst[rid] = 1'b1;
          end
          if (rlast) begin
            if (do_lat) begin
              if (sv_eng) begin
                void'(lat.end_span(longint'(rid), cyc));
              end else begin
                automatic longint ne_cur = ne[rid];
                automatic longint nb_cur = nb[rid];
                if (ne_cur >= nb_cur || (ne_cur % sn) == 0) begin
                  void'(std_perf_span_end(lat_ch, longint'(rid), cyc));
                end
                if (ne_cur < nb_cur) begin
                  ne[rid] = ne_cur + 1;
                end
              end
            end
            in_burst[rid] = 1'b0;
            outstanding--;
          end
        end
        if (arvalid && arready) begin
          outstanding++;
          if (do_lat) begin
            if (sv_eng) begin
              lat.begin_span(longint'(arid), cyc);
              first.begin_span(longint'(arid), cyc);
            end else begin
              if ((nb[arid] % sn) == 0) begin
                void'(std_perf_span_begin(lat_ch, longint'(arid), cyc));
                void'(std_perf_span_begin(first_ch, longint'(arid), cyc));
              end
              nb[arid]++;
            end
            std_perf_hist_rec(blen_ch, longint'(arlen) + 1);
          end
        end
        cyc++;
      end
    end
  end

  // Function: do_flush
  //
  // Flush inline AXI read counts and SV span state to the C core.
  function automatic void do_flush();
    if (!act) begin
      return;
    end
    if (do_cls) begin
      automatic longint acc = 0;
      automatic longint v;
      for (int i = 0; i < 5; i++) begin
        v = scaled(cnt[i], total, nsamp, i == 4, acc);
        if (nsamp > 0) begin
          std_perf_bins_add(cls_ch, i, v);
        end
        acc += v;
        cnt[i] = 0;
      end
      total = 0;
      nsamp = 0;
    end
    if (do_bw && bw_left != bw_win && std_perf_cfg::roi_on) begin
      std_perf_rate_add(bw_ch, cyc - 1, real'(bw_acc));
    end
    bw_acc = 0;
    if (lat != null) begin
      lat.tick(cyc);
      lat.flush(lat_ch);
      first.tick(cyc);
      first.flush(first_ch);
    end
  endfunction : do_flush

  // Function: do_clear
  //
  // Clear inline AXI read counts without recording them.
  function automatic void do_clear();
    foreach (cnt[i]) begin
      cnt[i] = 0;
    end
    total = 0;
    nsamp = 0;
    bw_acc = 0;
    if (lat != null) begin
      lat.clear();
      first.clear();
    end
  endfunction : do_clear

  //----------------------------------------------------------------------------
  // Class: std_perf_probe_hook
  //
  // Probe flushable hook bridging std_perf_registry to module counters.
  //----------------------------------------------------------------------------
  class std_perf_probe_hook extends std_perf_flushable;
    // Function: new
    //
    // Construct flushable hook.
    function new();
      super.new();
    endfunction : new

    // Function: flush
    //
    // Flush probe state to C.
    virtual function void flush();
      do_flush();
    endfunction : flush

    // Function: clear
    //
    // Clear inline probe state.
    virtual function void clear();
      do_clear();
    endfunction : clear
  endclass : std_perf_probe_hook

  std_perf_probe_hook m_hook;
  initial begin
    m_hook = new();
    std_perf_registry::add_flushable(m_hook);
  end
`endif

endmodule : std_perf_axi_rd_probe

//------------------------------------------------------------------------------
// MODULE: std_perf_axi_wr_probe
//
// Passive AXI4 Write channel performance probe measuring AW-to-B latency
// (~<NAME>.wr.lat~), burst length (~<NAME>.wr.beats~), strobe-weighted byte
// rate (~<NAME>.wr.bytes~), and W-channel cycle attribution
// (~<NAME>.wr.cycles~: ~beat,stall,starve,idle~).
//
// CONTRACT:
//   * Tracks per-ID FIFO ordering across ~2^IDW~ AXI IDs and strobe-enabled
//     payload bytes via ~$countones(wstrb)~.
//   * Warm ~!rst_n~ clears ~outstanding~, ~w_have_aw~, pending AW queue state,
//     and per-ID counters, and aborts all open ~wr.lat~ spans via
//     ~abort_all(cyc)~.
//------------------------------------------------------------------------------
//----------------------------------------------------------------------------
// Module: std_perf_axi_wr_probe
//
// Baseline module `std_perf_axi_wr_probe` for std_perf passive probes.
//----------------------------------------------------------------------------
module std_perf_axi_wr_probe #(
  parameter string NAME   = "",
  parameter int    IDW    = 4,
  parameter int    DW     = 64,
  parameter int    WINDOW = 1000
) (
  input logic            clk,
  input logic            rst_n,
  input logic            awvalid,
  input logic            awready,
  input logic [IDW-1:0]  awid,
  input logic [7:0]      awlen,
  input logic            wvalid,
  input logic            wready,
  input logic [DW/8-1:0] wstrb,
  input logic            bvalid,
  input logic            bready,
  input logic [IDW-1:0]  bid
);
  timeunit 1ns;
  timeprecision 1ps;

`ifndef STD_PERF_OFF
  import std_perf_pkg::*;
  import std_perf_probe_pkg::*;

  localparam int NID = 1 << IDW;

  string         prefix;
  bit            act;
  bit            do_lat;
  bit            do_bw;
  bit            do_cls;
  bit            sv_eng;
  bit            in_reset = 1'b1;
  bit            w_have_aw;
  longint        aw_q[$];
  std_perf_lspan lat;
  chandle        lat_ch;
  chandle        blen_ch;
  chandle        bw_ch;
  chandle        cls_ch;
  int            smp;
  int            gap;
  int            sn;
  longint        cnt[4];
  longint        total;
  longint        nsamp;
  longint        cyc;
  longint        outstanding;
  longint        bw_acc;
  longint        bw_win;
  longint        bw_left;
  longint        nb[NID];
  longint        ne[NID];

  initial begin
    prefix = (NAME == "") ? $sformatf("%m") : NAME;
    std_perf_cfg::load();
    smp = std_perf_cfg::sample;
    gap = first_gap();
    do_lat = std_perf_cfg::want({prefix, ".wr.lat"}, 2);
    do_bw  = std_perf_cfg::want({prefix, ".wr.bytes"});
    do_cls = std_perf_cfg::want({prefix, ".wr.cycles"});
    if (do_lat) begin
      sv_eng = std_perf_cfg::sv_spans && (std_perf_cfg::level < 3);
      sn = sv_eng ? 1 : span_n();
      lat_ch  = mk_span({prefix, ".wr.lat"}, sn);
      blen_ch = std_perf_hist_new({prefix, ".wr.beats"});
      if (sv_eng) begin
        lat = new();
      end
    end
    if (do_bw) begin
      bw_win = (std_perf_cfg::window > 0) ? std_perf_cfg::window : longint'(WINDOW);
      bw_left = bw_win;
      bw_ch = mk_rate({prefix, ".wr.bytes"}, bw_win);
    end
    if (do_cls) begin
      cls_ch = mk_bins({prefix, ".wr.cycles"}, "beat,stall,starve,idle");
    end
    act = do_lat || do_bw || do_cls;
  end

  always @(posedge clk) begin
    if (act) begin
      if (!rst_n) begin
        if (!in_reset) begin
          outstanding = 0;
          w_have_aw = 1'b0;
          aw_q.delete();
          for (int id = 0; id < NID; id++) begin
            nb[id] = 0;
            ne[id] = 0;
          end
          if (do_lat) begin
            if (sv_eng) begin
              lat.abort_all(cyc);
              lat.flush(lat_ch);
            end else begin
              void'(std_perf_span_abort_all(lat_ch, cyc));
            end
          end
          in_reset = 1'b1;
        end
      end else begin
        in_reset = 1'b0;
        if (std_perf_cfg::roi_on) begin
          if (do_cls) begin
            total++;
            gap--;
            if (gap == 0) begin
              gap = (smp == 1) ? 1 : std_perf_cfg::next_gap();
              nsamp++;
              cnt[wvalid ? (wready ? 0 : 1) : ((outstanding > 0) ? 2 : 3)]++;
            end
          end
          if (do_bw && wvalid && wready) begin
            bw_acc += $countones(wstrb);
          end
        end
        if (do_bw) begin
          bw_left--;
          if (bw_left == 0) begin
            if (std_perf_cfg::roi_on) begin
              std_perf_rate_add(bw_ch, cyc, real'(bw_acc));
            end
            bw_acc = 0;
            bw_left = bw_win;
          end
        end
        if (bvalid && bready) begin
          outstanding--;
          if (aw_q.size() > 0) begin
            void'(aw_q.pop_front());
          end
          w_have_aw = (aw_q.size() > 0);
          if (do_lat) begin
            if (sv_eng) begin
              void'(lat.end_span(longint'(bid), cyc));
            end else begin
              automatic longint ne_cur = ne[bid];
              automatic longint nb_cur = nb[bid];
              if (ne_cur >= nb_cur || (ne_cur % sn) == 0) begin
                void'(std_perf_span_end(lat_ch, longint'(bid), cyc));
              end
              if (ne_cur < nb_cur) begin
                ne[bid] = ne_cur + 1;
              end
            end
          end
        end
        if (awvalid && awready) begin
          outstanding++;
          aw_q.push_back(cyc);
          w_have_aw = 1'b1;
          if (do_lat) begin
            if (sv_eng) begin
              lat.begin_span(longint'(awid), cyc);
            end else begin
              if ((nb[awid] % sn) == 0) begin
                void'(std_perf_span_begin(lat_ch, longint'(awid), cyc));
              end
              nb[awid]++;
            end
            std_perf_hist_rec(blen_ch, longint'(awlen) + 1);
          end
        end
        cyc++;
      end
    end
  end

  // Function: do_flush
  //
  // Flush inline AXI write counts and SV span state to the C core.
  function automatic void do_flush();
    if (!act) begin
      return;
    end
    if (do_cls) begin
      automatic longint acc = 0;
      automatic longint v;
      for (int i = 0; i < 4; i++) begin
        v = scaled(cnt[i], total, nsamp, i == 3, acc);
        if (nsamp > 0) begin
          std_perf_bins_add(cls_ch, i, v);
        end
        acc += v;
        cnt[i] = 0;
      end
      total = 0;
      nsamp = 0;
    end
    if (do_bw && bw_left != bw_win && std_perf_cfg::roi_on) begin
      std_perf_rate_add(bw_ch, cyc - 1, real'(bw_acc));
    end
    bw_acc = 0;
    if (lat != null) begin
      lat.tick(cyc);
      lat.flush(lat_ch);
    end
  endfunction : do_flush

  // Function: do_clear
  //
  // Clear inline AXI write counts without recording them.
  function automatic void do_clear();
    foreach (cnt[i]) begin
      cnt[i] = 0;
    end
    total = 0;
    nsamp = 0;
    bw_acc = 0;
    if (lat != null) begin
      lat.clear();
    end
  endfunction : do_clear

  //----------------------------------------------------------------------------
  // Class: std_perf_probe_hook
  //
  // Probe flushable hook bridging std_perf_registry to module counters.
  //----------------------------------------------------------------------------
  class std_perf_probe_hook extends std_perf_flushable;
    // Function: new
    //
    // Construct flushable hook.
    function new();
      super.new();
    endfunction : new

    // Function: flush
    //
    // Flush probe state to C.
    virtual function void flush();
      do_flush();
    endfunction : flush

    // Function: clear
    //
    // Clear inline probe state.
    virtual function void clear();
      do_clear();
    endfunction : clear
  endclass : std_perf_probe_hook

  std_perf_probe_hook m_hook;
  initial begin
    m_hook = new();
    std_perf_registry::add_flushable(m_hook);
  end
`endif

endmodule : std_perf_axi_wr_probe

//------------------------------------------------------------------------------
// MODULE: std_perf_arb_probe
//
// Passive N-way arbiter probe recording per-requester wait histograms
// (~<NAME>.wait{req=<i>}~ rolled into ~<NAME>.wait~), grant share bins
// (~<NAME>.grants~), Jain's fairness index (<fairness>), and live starvation
// age (<oldest_wait>).
//
// CONTRACT:
//   * Wait starts on the first cycle ~req[i]~ asserts and ends on ~gnt[i]~.
//   * Warm ~!rst_n~ clears ~waiting~ and ~since~ for every requester so resets
//     never record cross-reset wait times or phantom starvation.
//------------------------------------------------------------------------------
//----------------------------------------------------------------------------
// Module: std_perf_arb_probe
//
// Baseline module `std_perf_arb_probe` for std_perf passive probes.
//----------------------------------------------------------------------------
module std_perf_arb_probe #(
  parameter string NAME = "",
  parameter int    N    = 4
) (
  input logic         clk,
  input logic         rst_n,
  input logic [N-1:0] req,
  input logic [N-1:0] gnt
);
  timeunit 1ns;
  timeprecision 1ps;

`ifndef STD_PERF_OFF
  import std_perf_pkg::*;
  import std_perf_probe_pkg::*;

  string  prefix;
  chandle wait_all_ch;
  chandle wait_ch[N];
  chandle grants_ch;
  longint cyc;
  longint since[N];
  longint grants[N];
  bit     waiting[N];
  bit     asked[N];
  bit     on;
  bit     do_gnt;
  bit     act;
  bit     in_reset = 1'b1;

  initial begin
    automatic string names = "";
    prefix = (NAME == "") ? $sformatf("%m") : NAME;
    std_perf_cfg::load();
    on     = std_perf_cfg::want({prefix, ".wait"}, 2);
    do_gnt = std_perf_cfg::want({prefix, ".grants"});
    act    = on || do_gnt;
    for (int i = 0; i < N; i++) begin
      names = {names, (i != 0 ? "," : ""), $sformatf("r%0d", i)};
    end
    if (do_gnt) begin
      grants_ch = mk_bins({prefix, ".grants"}, names);
    end
    if (on) begin
      wait_all_ch = std_perf_hist_new({prefix, ".wait"});
      for (int i = 0; i < N; i++) begin
        automatic chandle wch = std_perf_child(wait_all_ch, $sformatf("req=%0d", i));
        wait_ch[i] = wch;
        if (wch == null) begin
          std_perf_msg::error("STD_PERF", dv_dpi_last_error());
        end
      end
    end
  end

  always @(posedge clk) begin
    if (act) begin
      if (!rst_n) begin
        if (!in_reset) begin
          for (int i = 0; i < N; i++) begin
            waiting[i] = 1'b0;
            since[i] = 0;
          end
          in_reset = 1'b1;
        end
      end else begin
        in_reset = 1'b0;
        if (req != '0 || gnt != '0) begin
          for (int i = 0; i < N; i++) begin
            if (req[i] && !waiting[i]) begin
              waiting[i] = 1'b1;
              since[i] = cyc;
              asked[i] = 1'b1;
            end
            if (gnt[i]) begin
              if (std_perf_cfg::roi_on) begin
                grants[i]++;
                if (on && waiting[i]) begin
                  std_perf_hist_rec(wait_ch[i], cyc - since[i]);
                end
              end
              waiting[i] = 1'b0;
            end
          end
        end
        cyc++;
      end
    end
  end

  // Function: do_flush
  //
  // Flush inline arbiter grant counts to the C core.
  function automatic void do_flush();
    if (!do_gnt) begin
      return;
    end
    for (int i = 0; i < N; i++) begin
      std_perf_bins_add(grants_ch, i, grants[i]);
      grants[i] = 0;
    end
  endfunction : do_flush

  // Function: do_clear
  //
  // Clear inline arbiter grant counts without recording them.
  function automatic void do_clear();
    foreach (grants[i]) begin
      grants[i] = 0;
    end
  endfunction : do_clear

  //----------------------------------------------------------------------------
  // Class: std_perf_probe_hook
  //
  // Probe flushable hook bridging std_perf_registry to module counters.
  //----------------------------------------------------------------------------
  class std_perf_probe_hook extends std_perf_flushable;
    // Function: new
    //
    // Construct flushable hook.
    function new();
      super.new();
    endfunction : new

    // Function: flush
    //
    // Flush probe state to C.
    virtual function void flush();
      do_flush();
    endfunction : flush

    // Function: clear
    //
    // Clear inline probe state.
    virtual function void clear();
      do_clear();
    endfunction : clear
  endclass : std_perf_probe_hook

  std_perf_probe_hook m_hook;
  initial begin
    m_hook = new();
    std_perf_registry::add_flushable(m_hook);
  end

  //----------------------------------------------------------------------------
  // Function: fairness
  //
  // Return Jain's fairness index across all requesters that asserted ~req~ at
  // least once.
  //----------------------------------------------------------------------------
  function automatic real fairness();
    real x[$];
    for (int i = 0; i < N; i++) begin
      if (asked[i]) begin
        real v = 0.0;
        bit ok = 1'b0;
        if (do_gnt) begin
          ok = std_perf::try_get({prefix, ".grants"}, $sformatf("r%0d", i), v);
        end
        if (!ok) begin
          v = 0.0;
        end
        x.push_back(real'(grants[i]) + v);
      end
    end
    return std_perf::jain(x);
  endfunction : fairness

  //----------------------------------------------------------------------------
  // Function: oldest_wait
  //
  // Return age in cycles of the longest currently waiting requester (~0~ if
  // none waiting).
  //----------------------------------------------------------------------------
  function automatic longint oldest_wait();
    longint w = 0;
    for (int i = 0; i < N; i++) begin
      if (waiting[i] && (cyc - since[i]) > w) begin
        w = cyc - since[i];
      end
    end
    return w;
  endfunction : oldest_wait
`endif

endmodule : std_perf_arb_probe

//------------------------------------------------------------------------------
// MODULE: std_perf_class_probe
//
// Passive 1-of-N cycle slot classifier (~<NAME>.class~) for top-down pipeline
// slot attribution or cache lookup hit/miss classification.
//
// CONTRACT:
//   * Counts ~idx~ when ~rst_n && en && roi_on~. Any ~idx~ outside ~NAMES~ is
//     excluded from totals and reported once as an error on flush.
//------------------------------------------------------------------------------
//----------------------------------------------------------------------------
// Module: std_perf_class_probe
//
// Baseline module `std_perf_class_probe` for std_perf passive probes.
//----------------------------------------------------------------------------
module std_perf_class_probe #(
  parameter string NAME  = "",
  parameter string NAMES = "a,b",
  parameter int    IW    = 4
) (
  input logic          clk,
  input logic          rst_n,
  input logic          en,
  input logic [IW-1:0] idx
);
  timeunit 1ns;
  timeprecision 1ps;

`ifndef STD_PERF_OFF
  import std_perf_pkg::*;
  import std_perf_probe_pkg::*;

  string  prefix;
  string  names[$];
  bit     act;
  bit     told;
  chandle cls_ch;
  int     smp;
  int     gap;
  int     nn;
  longint cnt[1 << IW];
  longint total;
  longint nsamp;
  longint n_bad;

  initial begin
    automatic int s = 0;
    prefix = (NAME == "") ? $sformatf("%m") : NAME;
    for (int i = 0; i <= NAMES.len(); i++) begin
      if (i == NAMES.len() || NAMES.substr(i, i) == ",") begin
        names.push_back(NAMES.substr(s, i - 1));
        s = i + 1;
      end
    end
    std_perf_cfg::load();
    smp = std_perf_cfg::sample;
    gap = first_gap();
    nn = names.size();
    act = std_perf_cfg::want({prefix, ".class"});
    if (act) begin
      cls_ch = mk_bins({prefix, ".class"}, NAMES);
    end
  end

  always @(posedge clk) begin
    if (act && rst_n && en && std_perf_cfg::roi_on) begin
      automatic int idx_val = int'({1'b0, idx});
      if (idx_val >= nn) begin
        n_bad++;
      end else begin
        total++;
        gap--;
        if (gap == 0) begin
          gap = (smp == 1) ? 1 : std_perf_cfg::next_gap();
          nsamp++;
          cnt[idx]++;
        end
      end
    end
  end

  // Function: do_flush
  //
  // Flush inline slot classification counts to the C core.
  function automatic void do_flush();
    longint acc = 0;
    longint v;
    if (!act) begin
      return;
    end
    if (n_bad > 0 && !told) begin
      told = 1'b1;
      std_perf_msg::error("STD_PERF",
                          $sformatf("%s.class: idx >= %0d (no bin name) on %0d cycles, not counted",
                                    prefix, nn, n_bad));
    end
    for (int i = 0; i < nn; i++) begin
      v = scaled(cnt[i], total, nsamp, i == (nn - 1), acc);
      if (nsamp > 0) begin
        std_perf_bins_add(cls_ch, i, v);
      end
      acc += v;
    end
    foreach (cnt[i]) begin
      cnt[i] = 0;
    end
    total = 0;
    nsamp = 0;
  endfunction : do_flush

  // Function: do_clear
  //
  // Clear inline slot classification counts without recording them.
  function automatic void do_clear();
    foreach (cnt[i]) begin
      cnt[i] = 0;
    end
    total = 0;
    nsamp = 0;
  endfunction : do_clear

  //----------------------------------------------------------------------------
  // Class: std_perf_probe_hook
  //
  // Probe flushable hook bridging std_perf_registry to module counters.
  //----------------------------------------------------------------------------
  class std_perf_probe_hook extends std_perf_flushable;
    // Function: new
    //
    // Construct flushable hook.
    function new();
      super.new();
    endfunction : new

    // Function: flush
    //
    // Flush probe state to C.
    virtual function void flush();
      do_flush();
    endfunction : flush

    // Function: clear
    //
    // Clear inline probe state.
    virtual function void clear();
      do_clear();
    endfunction : clear
  endclass : std_perf_probe_hook

  std_perf_probe_hook m_hook;
  initial begin
    m_hook = new();
    std_perf_registry::add_flushable(m_hook);
  end
`endif

endmodule : std_perf_class_probe

//------------------------------------------------------------------------------
// MODULE: std_perf_timebase
//
// Reference clock cycle counter for <std_perf_time::now>, ~+PERF_WARMUP~
// auto-trigger, and periodic <std_perf::poll> watchdog evaluator.
//
// CONTRACT:
//   * Counts rising edges of ~clk~ while ~rst_n~ is high starting from ~0~.
//   * When ~+PERF_WARMUP=<N>~ is set (~N > 0~), invokes
//     <std_perf::start_measuring> once ~cycles == N~.
//   * ~POLL_EVERY == 0~ disables automatic polling; otherwise calls
//     <std_perf::poll> every ~POLL_EVERY~ active cycles.
//   * Instantiating more than one <std_perf_timebase> reports an error.
//------------------------------------------------------------------------------
//----------------------------------------------------------------------------
// Module: std_perf_timebase
//
// Baseline module `std_perf_timebase` for std_perf passive probes.
//----------------------------------------------------------------------------
module std_perf_timebase #(
  parameter int POLL_EVERY = 100
) (
  input logic clk,
  input logic rst_n
);
  timeunit 1ns;
  timeprecision 1ps;

`ifndef STD_PERF_OFF
  import std_perf_pkg::*;

  int left = POLL_EVERY;

  initial begin
    std_perf_cfg::load();
    if (std_perf_time::have_clock) begin
      std_perf_msg::error("STD_PERF_TIME", $sformatf("second std_perf_timebase at %m"));
    end
    std_perf_time::have_clock = 1'b1;
    std_perf_time::cycles = 0;
  end

  always @(posedge clk) begin
    if (rst_n) begin
      std_perf_time::cycles++;
      if (std_perf_cfg::warmup_cycles > 0 && std_perf_time::cycles == std_perf_cfg::warmup_cycles) begin
        std_perf::start_measuring();
      end
      if (POLL_EVERY > 0) begin
        left--;
        if (left == 0) begin
          left = POLL_EVERY;
          std_perf::poll();
        end
      end
    end
  end
`endif

endmodule : std_perf_timebase

`endif // STD_PERF_PROBES_SV
