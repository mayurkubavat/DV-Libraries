//------------------------------------------------------------------------------
//
// PACKAGE: dv_vec_pkg
//
// Test-vector runner for SystemVerilog library implementations. The SV twin of
// ~model/dv_vec.h~: executes identical `.vec` files, checks assertions, and
// emits line-by-line results compared by ~tools/dv_xcheck.py~.
//
// CONTRACT
//   * [vec.tokens] <parse> splits each non-blank, non-comment line into
//     whitespace-delimited tokens, recognizing `#` comments, `@t` timestamps,
//     and `=> v` return expectations.
//   * [vec.int] <dv_vec_line::u64> and <dv_vec_line::i64> parse `0x` hex or
//     signed/unsigned decimal (never octal) identically to ~model/dv_vec.h~.
//   * [vec.results] <dv_vec_runner::run> executes lines in order, prints
//     `VEC <file> PASSED|FAILED`, and writes cross-check records when `res` is
//     non-empty.
//
//------------------------------------------------------------------------------

package dv_vec_pkg;
  timeunit 1ns;
  timeprecision 1ns;

  typedef byte unsigned    ubyte_t;
  typedef longint unsigned u64_t;

  //----------------------------------------------------------------------------
  // Class: dv_vec_line
  //
  // Parsed representation of one `.vec` instruction line (see `[vec.tokens]`).
  //----------------------------------------------------------------------------
  class dv_vec_line;
    int     no = 32'd0;
    string  tok[$];
    longint at = -64'sd1;
    bit     has_ret = 1'b0;
    real    ret = 0.0;

    // Function: new
    //
    // Constructs an empty vector line with default sentinel values.
    function new();
      tok.delete();
    endfunction : new

    // Function: op
    //
    // Returns the operation token (`tok[0]`), or `""` when empty.
    function string op();
      return (tok.size() != 32'd0) ? tok[0] : "";
    endfunction : op

    // Function: n
    //
    // Returns the number of parsed tokens on this line.
    function int n();
      return tok.size();
    endfunction : n

    // Function: arg
    //
    // Returns token ~i~, or `""` when ~i~ is past the end of `tok`.
    function string arg(int i);
      return (i < tok.size()) ? tok[i] : "";
    endfunction : arg

    // Function: i64
    //
    // Returns token ~i~ parsed as a signed 64-bit integer (decimal or `0x` hex).
    function longint i64(int i);
      return longint'(u64(i));
    endfunction : i64

    // Function: u64
    //
    // Returns token ~i~ parsed as an unsigned 64-bit integer (`[vec.int]`).
    function longint unsigned u64(int i);
      return to_u64(arg(i));
    endfunction : u64

    // Function: to_u64
    //
    // Parses ~s~ as `0x` hex or decimal with optional leading `-` (`[vec.int]`).
    static function longint unsigned to_u64(string s);
      longint unsigned v  = 64'd0;
      longint          sg = 64'sd0;
      if ((s.len() > 32'd2) && (ubyte_t'(s[0]) == 8'h30) &&
          ((ubyte_t'(s[1]) == 8'h78) || (ubyte_t'(s[1]) == 8'h58))) begin
        void'($sscanf(s.substr(2, s.len() - 1), "%h", v));
      end else if ((s.len() > 32'd0) && (ubyte_t'(s[0]) == 8'h2d)) begin
        void'($sscanf(s, "%d", sg));
        v = u64_t'(sg);
      end else begin
        void'($sscanf(s, "%d", v));
      end
      return v;
    endfunction : to_u64

    // Function: r
    //
    // Returns token ~i~ parsed as a real number.
    function real r(int i);
      return arg(i).atoreal();
    endfunction : r
  endclass : dv_vec_line

  // Function: num
  //
  // Parses an expected numeric token ~t~ as a real or `0x`-prefixed hex value.
  function automatic real num(string t);
    longint unsigned v = 64'd0;
    if ((t.len() > 32'd2) && (ubyte_t'(t[0]) == 8'h30) &&
        ((ubyte_t'(t[1]) == 8'h78) || (ubyte_t'(t[1]) == 8'h58))) begin
      void'($sscanf(t.substr(2, t.len() - 1), "%h", v));
      return real'(v);
    end
    return t.atoreal();
  endfunction : num

  // Function: parse
  //
  // Splits source line ~s~ at line number ~no~ into a <dv_vec_line>, returning
  // `null` for blank or comment-only lines (`[vec.tokens]`).
  function automatic dv_vec_line parse(string s, int no);
    dv_vec_line l        = new();
    string      t        = "";
    bit         want_ret = 1'b0;
    l.no = no;
    for (int i = 0; i <= s.len(); i++) begin
      ubyte_t c = (i < s.len()) ? ubyte_t'(s[i]) : 8'h20;
      if (c == 8'h23) begin
        c = 8'h0a;
      end
      if ((c == 8'h20) || (c == 8'h09) || (c == 8'h0a) || (c == 8'h0d)) begin
        if (t.len() > 0) begin
          if (want_ret) begin
            l.has_ret = 1'b1;
            l.ret     = num(t);
            want_ret  = 1'b0;
          end else if (t == "=>") begin
            want_ret = 1'b1;
          end else if ((ubyte_t'(t[0]) == 8'h40) && (t.len() > 1)) begin
            l.at = longint'(dv_vec_line::to_u64(t.substr(1, t.len() - 1)));
          end else begin
            l.tok.push_back(t);
          end
          t = "";
        end
        if (c == 8'h0a) begin
          break;
        end
      end else begin
        t = {t, string'(c)};
      end
    end
    return (l.tok.size() != 0) ? l : null;
  endfunction : parse

  //----------------------------------------------------------------------------
  // Class: dv_vec_lib
  //
  // Abstract library adapter interface implemented by each SV library under
  // `.vec` cross-language verification.
  //----------------------------------------------------------------------------
  virtual class dv_vec_lib;
    string errors[$];

    // Function: op
    //
    // Executes one vector operation ~l~, returning `1` if recognized and setting
    // ~has_ret~ / ~ret~ when a value is returned.
    pure virtual function bit op(dv_vec_line l, output real ret, output bit has_ret);

    // Function: stat
    //
    // Reads statistic ~st~ on object ~obj~ into ~v~, returning `0` if absent.
    pure virtual function bit stat(string obj, string st, output real v);

    // Function: kind
    //
    // Returns object kind for comparator tolerance rules (`"-"` if none).
    pure virtual function string kind(string obj);

    // Function: collect_errors
    //
    // Moves errors reported by the library since the last line into `errors`.
    pure virtual function void collect_errors();

    // Function: now
    //
    // Returns current simulation time in vector units (default: `$time` in ns).
    virtual function longint now();
      return longint'($time);
    endfunction : now
  endclass : dv_vec_lib

  //----------------------------------------------------------------------------
  // Class: dv_vec_runner
  //
  // Executes a `.vec` suite against a <dv_vec_lib>, evaluates expectations, and
  // writes cross-check output records (`[vec.results]`).
  //----------------------------------------------------------------------------
  class dv_vec_runner;
    int n_chk = 32'd0;
    int n_bad = 32'd0;
    bit verbose = 1'b0;

    protected dv_vec_lib m_lib;
    protected string     m_vec;
    protected string     m_res;
    protected string     m_clause = "-";
    protected int        m_out    = 32'd0;
    protected bit        m_record = 1'b0;

    // Function: new
    //
    // Creates a runner targeting ~lib~ on vector file ~vec~ with optional output
    // results path ~res~ and per-check ~verbose~ logging.
    function new(dv_vec_lib lib, string vec, string res = "", bit verbose = 1'b0);
      m_lib        = lib;
      m_vec        = vec;
      m_res        = res;
      this.verbose = verbose;
    endfunction : new

    // Task: run
    //
    // Executes every line of `m_vec` in order (`at` lines advance time) and
    // updates `n_chk` and `n_bad` (`[vec.results]`).
    task run();
      dv_vec_line lines[$];
      int         fd = $fopen(m_vec, "r");
      string      s;
      int         no = 0;
      if (fd == 0) begin
        $display("VEC %s FAILED (cannot open)", m_vec);
        n_bad = 1;
        return;
      end
      while ($fgets(s, fd) != 0) begin
        dv_vec_line l;
        no++;
        l = parse(s, no);
        if (l != null) begin
          lines.push_back(l);
        end
      end
      $fclose(fd);
      m_out = (m_res != "") ? $fopen(m_res, "w") : 0;
      foreach (lines[i]) begin
        bit want_err = (i + 1 < lines.size()) && (lines[i + 1].op() == "error");
        if (lines[i].op() == "errors") begin  // [vec.record]
          m_record = (lines[i].arg(1) == "record");
          continue;
        end
        exec(lines[i]);
        m_lib.collect_errors();
        if (lines[i].op() == "error") begin
          continue;
        end
        if (m_record && !want_err) begin
          if (m_lib.errors.size() != 0) begin
            put(lines[i], "-", "errors", real'(m_lib.errors.size()));
          end
        end else if (want_err) begin  // [vec.error] [vec.count]
          n_chk++;
          if (m_lib.errors.size() == 0) begin
            fail(lines[i], "expected an error, none was reported");
          end else if ((lines[i + 1].n() > 1) && !has_text(m_lib.errors, lines[i + 1].arg(1))) begin
            fail(lines[i], {"expected an error containing '", lines[i + 1].arg(1), "', got: ", m_lib.errors[0]});
          end
        end else if (m_lib.errors.size() != 0) begin
          n_chk++;
          foreach (m_lib.errors[j]) begin
            fail(lines[i], {"unexpected error: ", m_lib.errors[j]});
          end
        end
        m_lib.errors.delete();
      end
      if (m_out != 0) begin
        $fclose(m_out);
      end
      if (n_bad == 0) begin
        $display("VEC %s PASSED (%0d checks)", m_vec, n_chk);
      end else begin
        $display("VEC %s FAILED (%0d of %0d checks)", m_vec, n_bad, n_chk);
      end
    endtask : run

    protected static function bit has_text(string q[$], string part);
      foreach (q[i]) begin
        for (int k = 0; (k + part.len()) <= q[i].len(); k++) begin
          if (q[i].substr(k, k + part.len() - 1) == part) begin
            return 1'b1;
          end
        end
      end
      return 1'b0;
    endfunction : has_text

    protected function void put(dv_vec_line l, string obj, string st, real v);
      if (m_out != 0) begin
        $fdisplay(m_out, "%0d %s %s %s %.17g", l.no, m_lib.kind(obj), obj, st, v);
      end
    endfunction : put

    protected function void put_missing(dv_vec_line l, string obj, string st);
      if (m_out != 0) begin
        $fdisplay(m_out, "%0d - %s %s missing", l.no, obj, st);
      end
    endfunction : put_missing

    protected function void fail(dv_vec_line l, string what);
      n_bad++;
      $display("FAIL line %0d [%s] %s", l.no, m_clause, what);
    endfunction : fail

    protected static function bit compare(real got, string op, real want, real tol);
      real d = got - want;
      if (d < 0.0) begin
        d = -d;
      end
      case (op)
        "==":    return got == want;
        "~":     return d <= tol;
        "<=":    return got <= want;
        ">=":    return got >= want;
        "<":     return got < want;
        ">":     return got > want;
        "!=":    return got != want;
        default: return 1'b0;
      endcase
    endfunction : compare

    protected task exec(dv_vec_line l);
      real   v;
      real   ret;
      bit    has_ret;
      string op = l.op();
      case (op)
        "clause": m_clause = l.arg(1);  // [vec.clause]
        "error":  ;
        "at": begin  // [vec.at]
          longint t = l.i64(1);
          if (t > m_lib.now()) begin
            #(t - m_lib.now());
          end
        end
        "query": begin  // [vec.query]
          string sts = l.arg(2);
          string st  = "";
          for (int i = 0; i <= sts.len(); i++) begin
            if ((i == sts.len()) || (ubyte_t'(sts[i]) == 8'h2c)) begin
              if (m_lib.stat(l.arg(1), st, v)) begin
                put(l, l.arg(1), st, v);
              end else begin
                put_missing(l, l.arg(1), st);
              end
              st = "";
            end else begin
              st = {st, string'(sts[i])};
            end
          end
        end
        "expect": begin  // [vec.expect]
          n_chk++;
          if (!m_lib.stat(l.arg(1), l.arg(2), v)) begin
            put_missing(l, l.arg(1), l.arg(2));
            fail(l, {l.arg(1), " ", l.arg(2), ": no such metric or stat"});
          end else begin
            put(l, l.arg(1), l.arg(2), v);
            if (!compare(v, l.arg(3), l.r(4), (l.n() > 5) ? l.r(5) : 0.0)) begin
              fail(l, $sformatf("%s %s = %.10g, expected %s %s %s",
                                l.arg(1), l.arg(2), v, l.arg(3), l.arg(4), l.arg(5)));
            end else if (verbose) begin
              $display("PASS line %0d [%s] %s %s", l.no, m_clause, l.arg(1), l.arg(2));
            end
          end
        end
        default: begin  // [vec.op]
          if (!m_lib.op(l, ret, has_ret)) begin
            n_chk++;
            fail(l, {"unknown operation '", op, "'"});
          end else begin
            if (has_ret) begin
              put(l, l.arg(1), {"ret:", op}, ret);
            end
            if (l.has_ret) begin
              n_chk++;
              if (!has_ret || (ret != l.ret)) begin
                fail(l, $sformatf("%s returned %.10g, expected %.10g", op, ret, l.ret));
              end
            end
          end
        end
      endcase
    endtask : exec
  endclass : dv_vec_runner
endpackage : dv_vec_pkg
