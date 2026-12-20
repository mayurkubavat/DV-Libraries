//------------------------------------------------------------------------------
// CLASS: std_perf_lspan
//
// Pure-SystemVerilog span engine used by probes under ~+PERF_SPAN_ENGINE=sv~.
// Pairs per-key spans in SV with zero per-event DPI overhead and flushes exact
// summary statistics to C on demand.
//
// CONTRACT:
//   * [fast.engine] Given identical <begin_span>, <end_span>, <abort_all>,
//     <clear>, and ROI transitions, <flush> produces identical statistics to
//     the C <std_perf_span> engine.
//------------------------------------------------------------------------------
`ifndef STD_PERF_LSPAN_SVH
`define STD_PERF_LSPAN_SVH

typedef struct {
  longint t;
  longint seq;
  bit     roi;
  int     gen;
} std_perf_lspan_beg_t;

// Pure-SV span pairing accumulator for +PERF_SPAN_ENGINE=sv.
class std_perf_lspan;

  protected std_perf_lspan_beg_t m_q[longint][$];
  protected longint              m_nb[longint];
  protected longint              m_ne[longint];
  protected int                  m_smp;
  protected std_perf_lhist       m_hist;
  protected longint              m_open_n;
  protected longint              m_out_max;
  protected longint              m_t0 = -1;
  protected longint              m_t_last;
  protected longint              m_begins;
  protected longint              m_reorders;
  protected longint              m_unmatched;
  protected longint              m_aborted;
  protected longint              m_seq;
  protected longint              m_max_done;
  protected longint              m_off_t;
  protected int                  m_gen;
  protected real                 m_area;

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Construct an SV span tracker using ~bits~ histogram precision.
  //----------------------------------------------------------------------------
  function new(int bits = -1);
    std_perf_cfg::load();
    m_smp = std_perf_cfg::span_sample;
    m_hist = new(bits);
  endfunction : new

  //----------------------------------------------------------------------------
  // Function: tick
  //
  // Integrate open-span area or ROI-off duration up to timestamp ~t~.
  //----------------------------------------------------------------------------
  extern function void tick(longint t);

  //----------------------------------------------------------------------------
  // Function: begin_span
  //
  // Record span start for ~key~ at timestamp ~t~.
  //----------------------------------------------------------------------------
  extern function void begin_span(longint key, longint t);

  //----------------------------------------------------------------------------
  // Function: end_span
  //
  // Close oldest open span for ~key~ at ~t~, returning latency or ~-1~.
  //----------------------------------------------------------------------------
  extern function longint end_span(longint key, longint t);

  //----------------------------------------------------------------------------
  // Function: abort_all
  //
  // Drop all open spans at ~t~ and count them in ~aborted~.
  //----------------------------------------------------------------------------
  extern function void abort_all(longint t);

  //----------------------------------------------------------------------------
  // Function: clear
  //
  // Drop recorded statistics while keeping currently open spans (warm-up reset).
  //----------------------------------------------------------------------------
  extern function void clear();

  //----------------------------------------------------------------------------
  // Function: flush
  //
  // Push latency histogram and concurrency stats into C span handle ~ch~.
  //----------------------------------------------------------------------------
  extern function void flush(chandle ch);

endclass : std_perf_lspan

// Implementation of std_perf_lspan::tick.
function void std_perf_lspan::tick(longint t);
  if (!std_perf_cfg::roi_on) begin
    if (m_t0 >= 0 && t > m_t_last) begin
      m_off_t += (t - m_t_last);
    end
    m_t_last = t;
    return;
  end
  if (m_t0 < 0) begin
    m_t0 = t;
    m_t_last = t;
  end
  if (t > m_t_last) begin
    m_area += real'(m_open_n) * real'(t - m_t_last);
    m_t_last = t;
  end
endfunction : tick

// Implementation of std_perf_lspan::begin_span.
function void std_perf_lspan::begin_span(longint key, longint t);
  longint k;
  tick(t);
  m_open_n++;
  if (std_perf_cfg::roi_on) begin
    m_begins++;
    if (m_open_n > m_out_max) begin
      m_out_max = m_open_n;
    end
  end
  if (!m_nb.exists(key)) begin
    m_nb[key] = 0;
  end
  k = m_nb[key];
  m_nb[key] = k + 1;
  if ((k % m_smp) == 0) begin
    std_perf_lspan_beg_t b;
    b.t = t;
    b.seq = m_seq++;
    b.roi = std_perf_cfg::roi_on;
    b.gen = m_gen;
    if (!m_q.exists(key)) begin
      m_q[key] = '{};
    end
    m_q[key].push_back(b);
  end
endfunction : begin_span

// Implementation of std_perf_lspan::end_span.
function longint std_perf_lspan::end_span(longint key, longint t);
  longint k;
  longint lat = -1;
  tick(t);
  if (!m_nb.exists(key)) begin
    if (std_perf_cfg::roi_on) begin
      m_unmatched++;
    end
    return -1;
  end
  if (!m_ne.exists(key)) begin
    m_ne[key] = 0;
  end
  begin
    longint ne_cur = m_ne[key];
    longint nb_cur = m_nb[key];
    if (ne_cur >= nb_cur) begin
      if (std_perf_cfg::roi_on) begin
        m_unmatched++;
      end
      return -1;
    end
  end
  k = m_ne[key];
  m_ne[key] = k + 1;
  m_open_n--;
  if ((k % m_smp) == 0 && m_q.exists(key) && m_q[key].size() > 0) begin
    std_perf_lspan_beg_t b = m_q[key].pop_front();
    lat = t - b.t;
    if (b.roi && std_perf_cfg::roi_on && b.gen == m_gen) begin
      m_hist.rec(lat, m_smp);
      if (b.seq < m_max_done) begin
        m_reorders += m_smp;
      end
    end
    if (b.seq > m_max_done) begin
      m_max_done = b.seq;
    end
  end
  return lat;
endfunction : end_span

// Implementation of std_perf_lspan::abort_all.
function void std_perf_lspan::abort_all(longint t);
  tick(t);
  if (std_perf_cfg::roi_on) begin
    m_aborted += m_open_n;
  end
  m_open_n = 0;
  m_q.delete();
  m_nb.delete();
  m_ne.delete();
endfunction : abort_all

// Implementation of std_perf_lspan::clear.
function void std_perf_lspan::clear();
  m_hist.clear();
  m_out_max = m_open_n;
  m_t0 = -1;
  m_begins = 0;
  m_reorders = 0;
  m_unmatched = 0;
  m_aborted = 0;
  m_area = 0.0;
  m_off_t = 0;
  m_gen++;
endfunction : clear

// Implementation of std_perf_lspan::flush.
function void std_perf_lspan::flush(chandle ch);
  m_hist.flush(ch);
  if (std_perf_span_set(ch, m_begins, m_open_n, m_out_max, m_area, (m_t0 < 0) ? 0 : m_t0, m_t_last, m_reorders,
                        m_unmatched, m_aborted, m_smp) != 0 ||
      std_perf_span_set_off(ch, m_off_t) != 0) begin
    std_perf_msg::error("STD_PERF", dv_dpi_last_error());
  end
endfunction : flush

`endif // STD_PERF_LSPAN_SVH
