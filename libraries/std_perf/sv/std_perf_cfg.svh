//------------------------------------------------------------------------------
// CLASS: std_perf_cfg
//
// Run-time configuration and plusarg loader for <std_perf_pkg>.
//
// Supported Plusargs:
//   +PERF_DISABLE          - Disable probe collection and summary table (~level=0~)
//   +PERF_REPORT=<file>    - Output report path (.json emits schema "std_perf/1")
//   +PERF_TRACE=<arg>      - Perfetto trace .json path or metric glob filter
//   +PERF_BUDGET=<file>    - SLA budget file checked automatically at <std_perf::finish>
//   +PERF_WARMUP=<cycles>  - Defer ROI measurement for the first N timebase cycles
//   +PERF_LEVEL=<0..3>     - Detail level: 0=off, 1=rates/bins/gauges, 2=+latencies, 3=+trace
//   +PERF_EN=<glob>        - Enable only matching metric names (default "*")
//   +PERF_DIS=<glob>       - Exclude matching metric names
//   +PERF_SAMPLE=<n>       - Sample 1 in n cycles using private xorshift64 jitter
//   +PERF_SPAN_SAMPLE=<n>  - Sample 1 in n spans per key, scaling counts by n
//   +PERF_BITS=<1..16>     - Histogram log-linear precision bits (default 7)
//   +PERF_WINDOW=<ticks>   - Override probe tumbling-window width
//   +PERF_MAX_LABELS=<n>   - Max distinct {k=v} label sets per metric (default 16384)
//   +PERF_SPAN_ENGINE=<e>  - "c" (default) or "sv" (<std_perf_lspan> fast path)
//   +PERF_QUIET            - Suppress PASS info lines during budget checks
//
// CONTRACT:
//   * [knob.load] <load> parses plusargs once on first call and is idempotent
//     thereafter. Sample factors below ~1~ clamp to ~1~.
//   * [knob.want] <want> returns ~1~ iff ~level >= min_level~, ~name~ matches
//     ~en_glob~, and ~name~ does not match ~dis_glob~.
//   * [knob.gap] <next_gap> uses a private ~xorshift64~ PRNG (~rs~) rather than
//     ~$urandom~ so performance instrumentation never perturbs test stimulus
//     random stability.
//------------------------------------------------------------------------------
`ifndef STD_PERF_CFG_SVH
`define STD_PERF_CFG_SVH

// Run-time configuration and plusarg knob container.
class std_perf_cfg;

  static bit              loaded;
  static int              level         = 2;
  static string           en_glob       = "*";
  static string           dis_glob      = "";
  static int              sample        = 1;
  static bit              sample_fixed  = 0;
  static int              span_sample   = 1;
  static int              bits          = 7;
  static longint          window        = 0;
  static string           trace_glob    = "";
  static string           trace_file    = "std_perf_trace.json";
  static longint          trace_max     = 1000000;
  static string           report_file   = "";
  static bit              sv_spans      = 0;
  static string           budget_file   = "";
  static longint          warmup_cycles = 0;
  static bit              roi_on        = 1;
  static int              max_labels    = 16384;
  static longint unsigned rs            = 64'h9E37_79B9_7F4A_7C15;

  //----------------------------------------------------------------------------
  // Function: load
  //
  // Parse ~+PERF_*~ plusargs once and initialize C core precision, label cap,
  // warm-up ROI state, and optional Perfetto trace output.
  //----------------------------------------------------------------------------
  extern static function void load();

  //----------------------------------------------------------------------------
  // Function: want
  //
  // Return ~1~ when metric ~name~ at ~min_level~ is enabled by current knobs.
  //----------------------------------------------------------------------------
  extern static function bit want(string name, int min_level = 1);

  //----------------------------------------------------------------------------
  // Function: next_gap
  //
  // Return cycle gap to next sampled observation in ~[sample/2, 3*sample/2)~.
  //----------------------------------------------------------------------------
  extern static function int next_gap();

endclass : std_perf_cfg

// Implementation of std_perf_cfg::load.
function void std_perf_cfg::load();
  string tr_arg;
  string eng;
  if (loaded) begin
    return;
  end
  loaded = 1'b1;
  void'($value$plusargs("PERF_LEVEL=%d", level));
  if ($test$plusargs("PERF_DISABLE")) begin
    level = 0;
  end
  void'($value$plusargs("PERF_EN=%s", en_glob));
  void'($value$plusargs("PERF_DIS=%s", dis_glob));
  void'($value$plusargs("PERF_SAMPLE=%d", sample));
  void'($value$plusargs("PERF_SPAN_SAMPLE=%d", span_sample));
  sample_fixed = $test$plusargs("PERF_SAMPLE_FIXED");
  void'($value$plusargs("PERF_BITS=%d", bits));
  void'($value$plusargs("PERF_WINDOW=%d", window));
  void'($value$plusargs("PERF_TRACE_MAX=%d", trace_max));
  void'($value$plusargs("PERF_TRACE_FILE=%s", trace_file));
  if ($value$plusargs("PERF_TRACE=%s", tr_arg)) begin
    if (tr_arg.len() > 5 && tr_arg.substr(tr_arg.len() - 5, tr_arg.len() - 1) == ".json") begin
      trace_file = tr_arg;
      if (trace_glob == "") begin
        trace_glob = "*";
      end
    end else begin
      trace_glob = tr_arg;
    end
  end
  void'($value$plusargs("PERF_REPORT=%s", report_file));
  void'($value$plusargs("PERF_BUDGET=%s", budget_file));
  void'($value$plusargs("PERF_WARMUP=%d", warmup_cycles));
  if ($value$plusargs("PERF_MAX_LABELS=%d", max_labels)) begin
    std_perf_set_max_label_sets(max_labels);
  end
  if ($test$plusargs("PERF_QUIET")) begin
    std_perf_msg::quiet = 1'b1;
  end
  if ($value$plusargs("PERF_SPAN_ENGINE=%s", eng)) begin
    sv_spans = (eng == "sv");
  end
  if (sample < 1) begin
    sample = 1;
  end
  if (span_sample < 1) begin
    span_sample = 1;
  end
  std_perf_set_hist_bits(bits);
  if (warmup_cycles > 0) begin
    std_perf_roi(0);
    roi_on = 1'b0;
  end
  if (trace_glob != "" && level > 0) begin
    if (std_perf_trace_open(trace_file, trace_glob, trace_max, 1.0) != 0) begin
      std_perf_msg::error("STD_PERF", dv_dpi_last_error());
    end
  end
endfunction : load

// Implementation of std_perf_cfg::want.
function bit std_perf_cfg::want(string name, int min_level = 1);
  load();
  if (level < min_level) begin
    return 1'b0;
  end
  if (std_perf_glob(en_glob, name) == 0) begin
    return 1'b0;
  end
  return (dis_glob == "") || (std_perf_glob(dis_glob, name) == 0);
endfunction : want

// Implementation of std_perf_cfg::next_gap.
function int std_perf_cfg::next_gap();
  if (sample <= 1) begin
    return 1;
  end
  if (sample_fixed) begin
    return sample;
  end
  rs ^= rs << 13;
  rs ^= rs >> 7;
  rs ^= rs << 17;
  return (sample / 2) + int'(rs % longint'(sample));
endfunction : next_gap

`endif // STD_PERF_CFG_SVH
