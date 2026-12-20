//------------------------------------------------------------------------------
// CLASS: std_perf_lhist
//
// Pure-SystemVerilog HDR log-linear histogram matching the C core's exact
// bucket geometry so hot probe paths record with zero DPI crossings and flush
// once at end-of-test.
//
// CONTRACT:
//   * [fast.engine] Bucket boundaries and exact summary moments match
//     ~c/std_perf.c~ bit-for-bit across all precision settings.
//------------------------------------------------------------------------------
`ifndef STD_PERF_LHIST_SVH
`define STD_PERF_LHIST_SVH

// Pure-SV HDR histogram accumulator for zero-DPI hot paths.
class std_perf_lhist;

  int     hb;
  int     hsub;
  int     hn;
  longint c[];
  longint n;
  longint mn;
  longint mx;
  real    sum;
  real    sumsq;

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Construct an empty SV histogram with ~bits~ precision (~-1~ uses
  // <std_perf_cfg::bits>).
  //----------------------------------------------------------------------------
  extern function new(int bits = -1);

  //----------------------------------------------------------------------------
  // Function: clear
  //
  // Reset all bucket counts and moments to empty.
  //----------------------------------------------------------------------------
  extern function void clear();

  //----------------------------------------------------------------------------
  // Function: rec
  //
  // Record value ~v~ with multiplicity ~w~ (~v < 0~ clamped to ~0~).
  //----------------------------------------------------------------------------
  extern function void rec(longint v, longint w = 1);

  //----------------------------------------------------------------------------
  // Function: flush
  //
  // Push non-empty buckets and moments into C handle ~h~, then <clear>.
  //----------------------------------------------------------------------------
  extern function void flush(chandle h);

endclass : std_perf_lhist

// Implementation of std_perf_lhist::new.
function std_perf_lhist::new(int bits = -1);
  int b = bits;
  if (b < 0) begin
    std_perf_cfg::load();
    b = std_perf_cfg::bits;
  end
  hb = b;
  hsub = 1 << (b - 1);
  hn = (1 << b) + (64 - b) * hsub;
  c = new[hn];
  clear();
endfunction : new

// Implementation of std_perf_lhist::clear.
function void std_perf_lhist::clear();
  foreach (c[i]) begin
    c[i] = 0;
  end
  n = 0;
  sum = 0.0;
  sumsq = 0.0;
  mn = 64'h7fff_ffff_ffff_ffff;
  mx = 0;
endfunction : clear

// Implementation of std_perf_lhist::rec.
function void std_perf_lhist::rec(longint v, longint w = 1);
  int idx;
  longint val = (v < 0) ? 0 : v;
  if (val < (longint'(1) << hb)) begin
    idx = int'(val);
  end else begin
    int m = $clog2(val + 1) - 1;
    int shift = m - (hb - 1);
    idx = (1 << hb) + (shift - 1) * hsub + int'((val >> shift) - hsub);
  end
  c[idx] += w;
  n += w;
  sum += real'(val) * real'(w);
  sumsq += real'(val) * real'(val) * real'(w);
  if (val < mn) begin
    mn = val;
  end
  if (val > mx) begin
    mx = val;
  end
endfunction : rec

// Implementation of std_perf_lhist::flush.
function void std_perf_lhist::flush(chandle h);
  if (n == 0) begin
    return;
  end
  foreach (c[i]) begin
    if (c[i] != 0 && std_perf_hist_add_bucket(h, hb, i, c[i]) != 0) begin
      std_perf_msg::error("STD_PERF", dv_dpi_last_error());
      break;
    end
  end
  void'(std_perf_hist_add_summary(h, n, sum, sumsq, mn, mx));
  clear();
endfunction : flush

`endif // STD_PERF_LHIST_SVH
