//------------------------------------------------------------------------------
// CLASS: std_perf_txn
//
// Parameterized multi-stage transaction latency and bandwidth tracker for
// monitors, scoreboards, and UVM analysis ports.
//
// Example:
//| class axi_rd_txn extends std_perf_txn #(axi_item);
//|   function new();
//|     super.new("soc.dma.rd", "first_beat", 1000);
//|   endfunction : new
//|   virtual function longint key(axi_item t); return t.id; endfunction : key
//|   virtual function string labels(axi_item t); return $sformatf("qos=%0d", t.qos); endfunction : labels
//|   virtual function longint bytes(axi_item t); return (t.len + 1) * 8; endfunction : bytes
//| endclass : axi_rd_txn
//
// CONTRACT:
//   * [txn.key] <key> pairs start/stage/finish events; identical keys complete
//     in FIFO start order while distinct keys complete in any order.
//   * [txn.labels] <labels> is evaluated once at <start> and remembered across
//     stages and <finish>.
//   * [txn.stage] <stage> closes the oldest open transaction of ~key(t)~ that
//     has not yet reached ~stage_name~.
//   * [txn.finish] <finish> closes ~N.lat~, cancels any unreached stages
//     (incrementing ~aborted~ on those stages), and records <bytes>.
//   * [txn.abort] <abort_all> cancels all open transactions and unreached
//     stages cleanly during mid-test resets.
//------------------------------------------------------------------------------
`ifndef STD_PERF_TXN_SVH
`define STD_PERF_TXN_SVH

// Parameterized transaction latency and stage tracker.
virtual class std_perf_txn #(type T = int);

  protected string             m_name        = "";
  protected string             m_stage_names[$] = '{};
  protected std_perf_span      m_lat         = null;
  protected std_perf_span      m_stage[$]    = '{};
  protected std_perf_rate      m_bw          = null;
  protected std_perf_txn_open  m_open[longint][$];
  protected longint            m_n_open      = 0;

  //----------------------------------------------------------------------------
  // Function: new
  //
  // Create transaction tracker ~name~ with optional comma-separated ~stages~
  // and optional ~bw_window~ (> 0 creates ~<name>.bytes~ rate).
  //----------------------------------------------------------------------------
  function new(string name, string stages = "", longint bw_window = 0);
    int s = 0;
    m_name = name;
    m_lat = new({name, ".lat"});
    for (int i = 0; i <= stages.len(); i++) begin
      if (stages.len() > 0 && (i == stages.len() || stages.substr(i, i) == ",")) begin
        string st = stages.substr(s, i - 1);
        std_perf_span sp = new({name, ".", st});
        m_stage_names.push_back(st);
        m_stage.push_back(sp);
        s = i + 1;
      end
    end
    if (bw_window > 0) begin
      m_bw = new({name, ".bytes"}, bw_window);
    end
  endfunction : new

  //----------------------------------------------------------------------------
  // Function: key
  //
  // Extract pairing identifier (AXI ID, tag, sequence ID) from item ~t~.
  //----------------------------------------------------------------------------
  pure virtual function longint key(T t);

  //----------------------------------------------------------------------------
  // Function: labels
  //
  // Optional ~"k=v[,k=v]"~ label extractor evaluated at <start>.
  //----------------------------------------------------------------------------
  virtual function string labels(T t);
    return "";
  endfunction : labels

  //----------------------------------------------------------------------------
  // Function: bytes
  //
  // Optional payload byte count recorded at <finish> when ~bw_window > 0~.
  //----------------------------------------------------------------------------
  virtual function longint bytes(T t);
    return 0;
  endfunction : bytes

  //----------------------------------------------------------------------------
  // Function: start
  //
  // Record start of transaction ~t~ at timestamp ~at~ (~-1~ = now).
  //----------------------------------------------------------------------------
  function void start(T t, longint at = -1);
    longint k = key(t);
    longint now = std_perf_time::resolve(at);
    string lb = labels(t);
    std_perf_txn_open o = new();
    o.lat = (lb == "") ? m_lat : m_lat.by(lb);
    o.lat.begin_span(k, now);
    foreach (m_stage[i]) begin
      std_perf_span sp = (lb == "") ? m_stage[i] : m_stage[i].by(lb);
      sp.begin_span(k, now);
      o.st.push_back(sp);
      o.reached.push_back(1'b0);
    end
    if (m_bw != null) begin
      o.bw = (lb == "") ? m_bw : m_bw.by(lb);
    end
    if (!m_open.exists(k)) begin
      m_open[k] = '{};
    end
    m_open[k].push_back(o);
    m_n_open++;
  endfunction : start

  //----------------------------------------------------------------------------
  // Function: stage
  //
  // Record intermediate ~stage_name~ completion for ~t~ at ~at~.
  //----------------------------------------------------------------------------
  function void stage(T t, string stage_name, longint at = -1);
    int si = m_stage_index(stage_name);
    longint k = key(t);
    if (si < 0) begin
      return;
    end
    if (m_open.exists(k)) begin
      foreach (m_open[k][j]) begin
        if (!m_open[k][j].reached[si]) begin
          void'(m_open[k][j].st[si].end_span(k, std_perf_time::resolve(at)));
          m_open[k][j].reached[si] = 1'b1;
          return;
        end
      end
    end
    void'(m_stage[si].end_span(k, std_perf_time::resolve(at)));
    std_perf_msg::error("STD_PERF_TXN", $sformatf("%s: stage '%s' for key %0d with no open transaction",
                                                  m_name, stage_name, k));
  endfunction : stage

  //----------------------------------------------------------------------------
  // Function: finish
  //
  // Complete oldest open transaction for ~key(t)~ at ~at~.
  //----------------------------------------------------------------------------
  function void finish(T t, longint at = -1);
    longint k = key(t);
    longint now = std_perf_time::resolve(at);
    std_perf_txn_open o;
    if (!m_open.exists(k) || m_open[k].size() == 0) begin
      void'(m_lat.end_span(k, now));
      std_perf_msg::error("STD_PERF_TXN", $sformatf("%s: finish for key %0d with no open transaction", m_name, k));
      return;
    end
    o = m_open[k].pop_front();
    if (m_open[k].size() == 0) begin
      m_open.delete(k);
    end
    m_n_open--;
    void'(o.lat.end_span(k, now));
    foreach (o.st[i]) begin
      if (!o.reached[i]) begin
        void'(o.st[i].cancel(k, now));
      end
    end
    if (o.bw != null) begin
      o.bw.add(real'(bytes(t)), now);
    end
  endfunction : finish

  //----------------------------------------------------------------------------
  // Function: cancel
  //
  // Cancel oldest open transaction for ~key(t)~ without recording latency.
  //----------------------------------------------------------------------------
  function void cancel(T t, longint at = -1);
    longint k = key(t);
    longint now = std_perf_time::resolve(at);
    std_perf_txn_open o;
    if (!m_open.exists(k) || m_open[k].size() == 0) begin
      std_perf_msg::error("STD_PERF_TXN", $sformatf("%s: cancel for key %0d with no open transaction", m_name, k));
      return;
    end
    o = m_open[k].pop_front();
    if (m_open[k].size() == 0) begin
      m_open.delete(k);
    end
    m_n_open--;
    void'(o.lat.cancel(k, now));
    foreach (o.st[i]) begin
      if (!o.reached[i]) begin
        void'(o.st[i].cancel(k, now));
      end
    end
  endfunction : cancel

  //----------------------------------------------------------------------------
  // Function: abort_all
  //
  // Abort all open transactions at ~at~, returning count aborted.
  //----------------------------------------------------------------------------
  function longint abort_all(longint at = -1);
    longint now = std_perf_time::resolve(at);
    longint n = m_n_open;
    foreach (m_open[k]) begin
      foreach (m_open[k][j]) begin
        void'(m_open[k][j].lat.cancel(k, now));
        foreach (m_open[k][j].st[i]) begin
          if (!m_open[k][j].reached[i]) begin
            void'(m_open[k][j].st[i].cancel(k, now));
          end
        end
      end
    end
    m_open.delete();
    m_n_open = 0;
    return n;
  endfunction : abort_all

  //----------------------------------------------------------------------------
  // Function: name
  //
  // Return base name of this transaction tracker.
  //----------------------------------------------------------------------------
  function string name();
    return m_name;
  endfunction : name

  //----------------------------------------------------------------------------
  // Function: outstanding
  //
  // Return count of currently open transactions.
  //----------------------------------------------------------------------------
  function longint outstanding();
    return m_n_open;
  endfunction : outstanding

  //----------------------------------------------------------------------------
  // Function: oldest_age
  //
  // Return age of oldest open transaction at ~at~, or ~-1~ when none open.
  //----------------------------------------------------------------------------
  function longint oldest_age(longint at = -1);
    return m_lat.oldest_age(std_perf_time::resolve(at));
  endfunction : oldest_age

  //----------------------------------------------------------------------------
  // Function: latency
  //
  // Return underlying ~<name>.lat~ <std_perf_span> handle.
  //----------------------------------------------------------------------------
  function std_perf_span latency();
    return m_lat;
  endfunction : latency

  //----------------------------------------------------------------------------
  // Function: bandwidth
  //
  // Return underlying ~<name>.bytes~ <std_perf_rate> handle (~null~ if none).
  //----------------------------------------------------------------------------
  function std_perf_rate bandwidth();
    return m_bw;
  endfunction : bandwidth

  //----------------------------------------------------------------------------
  // Function: stage_span
  //
  // Return <std_perf_span> handle for ~stage_name~ (~null~ if unknown).
  //----------------------------------------------------------------------------
  function std_perf_span stage_span(string stage_name);
    int si = m_stage_index(stage_name);
    return (si < 0) ? null : m_stage[si];
  endfunction : stage_span

  protected function int m_stage_index(string s);
    foreach (m_stage_names[i]) begin
      if (m_stage_names[i] == s) begin
        return i;
      end
    end
    std_perf_msg::error("STD_PERF_TXN", $sformatf("%s has no stage '%s'", m_name, s));
    return -1;
  endfunction : m_stage_index

endclass : std_perf_txn

`endif // STD_PERF_TXN_SVH
