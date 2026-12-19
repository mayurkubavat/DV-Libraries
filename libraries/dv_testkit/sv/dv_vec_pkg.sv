// dv_vec_pkg.sv - test-vector runner for SV library implementations.
//
// The SV twin of model/dv_vec.h: the same .vec file, the same checks, the
// same results file, so tools/dv_xcheck.py can compare the SV run with the
// reference model run line by line. A library supplies one class derived
// from dv_vec_lib that executes its operations; the runner handles the
// generic lines (clause, at, query, expect, error, "=> v").
//
//   dv_vec_runner r = new(my_lib, "+VEC file", "+OUT file");
//   r.run();   // task: "at T" lines wait until time T
//
// Format: dv_testkit/README.md. Behaviour: the dv_vec CONTRACT in
// model/dv_vec.h (vec.* clauses), which both runners follow.
package dv_vec_pkg;
  timeunit 1ns;
  timeprecision 1ns;

  // One parsed vector line (see [vec.tokens]).
  class dv_vec_line;
    int     no;
    string  tok[$];
    longint at = -1;   // "@t": explicit time, else -1 (now)
    bit     has_ret;   // "=> v"
    real    ret;

    // The op (first token), the token count, and token i ("" past the end).
    function string op(); return (tok.size() != 0) ? tok[0] : ""; endfunction
    function int    n();  return tok.size(); endfunction
    function string arg(int i); return i < tok.size() ? tok[i] : ""; endfunction
    // Integers are decimal, or hex with "0x" (never octal), on both runners.
    function longint i64(int i); return longint'(u64(i)); endfunction
    // Token i as an unsigned integer (two's complement for "-n"), see [vec.int].
    function longint unsigned u64(int i); return to_u64(arg(i)); endfunction
    // Integer text: "0x" hex, else decimal with optional "-" (see [vec.int]).
    static function longint unsigned to_u64(string s);
      longint unsigned v = 0;
      longint sg = 0;
      if (s.len() > 2 && s[0] == "0" && (s[1] == "x" || s[1] == "X")) void'($sscanf(s.substr(2, s.len() - 1), "%h", v));
      else if (s.len() > 0 && s[0] == "-") begin void'($sscanf(s, "%d", sg)); v = sg; end
      else void'($sscanf(s, "%d", v));
      return v;
    endfunction
    // Token i as a real.
    function real r(int i); return arg(i).atoreal(); endfunction
  endclass

  // An expected value: a real, or 0x hex (as the C++ runner's strtod).
  function automatic real num(string t);
    longint unsigned v = 0;
    if (t.len() > 2 && t[0] == "0" && (t[1] == "x" || t[1] == "X")) begin
      void'($sscanf(t.substr(2, t.len() - 1), "%h", v));
      return real'(v);
    end
    return t.atoreal();
  endfunction

  // Split one line into a dv_vec_line; null for a blank or comment line [vec.tokens].
  function automatic dv_vec_line parse(string s, int no);
    dv_vec_line l = new();
    string t = "";
    bit want_ret = 0;
    l.no = no;
    for (int i = 0; i <= s.len(); i++) begin
      byte c = (i < s.len()) ? s[i] : 8'h20;
      if (c == "#") c = 8'h0a;
      if (c == " " || c == "\t" || c == 8'h0a || c == 8'h0d) begin
        if (t.len() > 0) begin
          if (want_ret) begin l.has_ret = 1; l.ret = num(t); want_ret = 0; end
          else if (t == "=>") want_ret = 1;
          else if (t[0] == "@" && t.len() > 1) l.at = longint'(dv_vec_line::to_u64(t.substr(1, t.len() - 1)));  // [vec.int]
          else l.tok.push_back(t);
          t = "";
        end
        if (c == 8'h0a) break;
      end else t = {t, string'(c)};
    end
    return (l.tok.size() != 0) ? l : null;
  endfunction

  // What a library implementation provides to the runner: its ops, its stats,
  // its errors, and (optionally) a time base.
  virtual class dv_vec_lib;
    string errors[$];   // misuse reported by the library since the last op

    // Execute one operation; 0 for an unknown op. Set has_ret/ret when the
    // operation returns a value. Move library errors into 'errors'.
    pure virtual function bit op(dv_vec_line l, output real ret, output bit has_ret);
    // One stat; 0 when the object or stat does not exist (no error).
    pure virtual function bit stat(string obj, string st, output real v);
    // Kind of an object for the comparator's tolerance rules ("-" if none).
    pure virtual function string kind(string obj);
    // Called after every line: move the library's reported errors to 'errors'.
    pure virtual function void collect_errors();
    // Current time in vector units (default: $time in this package's 1ns).
    virtual function longint now(); return longint'($time); endfunction
  endclass

  // Runs one vector on a dv_vec_lib, checks it and writes the results file.
  class dv_vec_runner;
    int    n_chk, n_bad;
    bit    verbose;
    protected dv_vec_lib m_lib;
    protected string m_vec, m_res, m_clause = "-";
    protected int    m_out;

    // vec = the .vec file, res = the results file ("" = none); verbose also
    // prints each passing expect.
    function new(dv_vec_lib lib, string vec, string res = "", bit verbose = 0);
      m_lib = lib; m_vec = vec; m_res = res; this.verbose = verbose;
    endfunction

    // Runs every line in order ("at" lines wait); n_bad is the failure count
    // afterwards (see [vec.results]).
    task run();
      dv_vec_line lines[$];
      int fd = $fopen(m_vec, "r");
      string s;
      int no = 0;
      if (fd == 0) begin
        $display("VEC %s FAILED (cannot open)", m_vec);
        n_bad = 1;
        return;
      end
      while ($fgets(s, fd) != 0) begin
        dv_vec_line l;
        no++;
        l = parse(s, no);
        if (l != null) lines.push_back(l);
      end
      $fclose(fd);
      m_out = (m_res != "") ? $fopen(m_res, "w") : 0;
      foreach (lines[i]) begin
        bit want_err = (i + 1 < lines.size()) && lines[i + 1].op() == "error";
        if (lines[i].op() == "errors") begin  // [vec.record] "errors record": count them instead of failing
          m_record = lines[i].arg(1) == "record";
          continue;
        end
        exec(lines[i]);
        m_lib.collect_errors();
        if (lines[i].op() == "error") continue;
        if (m_record && !want_err) begin
          if (m_lib.errors.size() != 0) put(lines[i], "-", "errors", m_lib.errors.size());
        end else if (want_err) begin  // [vec.error] [vec.count]
          n_chk++;
          if (m_lib.errors.size() == 0) fail(lines[i], "expected an error, none was reported");
          else if (lines[i + 1].n() > 1 && !has_text(m_lib.errors, lines[i + 1].arg(1)))
            fail(lines[i], {"expected an error containing '", lines[i + 1].arg(1), "', got: ", m_lib.errors[0]});
        end else if (m_lib.errors.size() != 0) begin
          n_chk++;
          foreach (m_lib.errors[j]) fail(lines[i], {"unexpected error: ", m_lib.errors[j]});
        end
        m_lib.errors.delete();
      end
      if (m_out != 0) $fclose(m_out);
      if (n_bad == 0) $display("VEC %s PASSED (%0d checks)", m_vec, n_chk);  // [vec.results]
      else $display("VEC %s FAILED (%0d of %0d checks)", m_vec, n_bad, n_chk);
    endtask

    protected static function bit has_text(string q[$], string part);
      foreach (q[i])
        for (int k = 0; k + part.len() <= q[i].len(); k++)
          if (q[i].substr(k, k + part.len() - 1) == part) return 1;
      return 0;
    endfunction

    protected bit m_record;
    protected function void put(dv_vec_line l, string obj, string st, real v);
      if (m_out != 0) $fdisplay(m_out, "%0d %s %s %s %.17g", l.no, m_lib.kind(obj), obj, st, v);
    endfunction
    protected function void put_missing(dv_vec_line l, string obj, string st);
      if (m_out != 0) $fdisplay(m_out, "%0d - %s %s missing", l.no, obj, st);
    endfunction
    protected function void fail(dv_vec_line l, string what);
      n_bad++;
      $display("FAIL line %0d [%s] %s", l.no, m_clause, what);
    endfunction
    protected static function bit compare(real got, string op, real want, real tol);
      real d = got - want;
      if (d < 0) d = -d;
      case (op)
        "==": return got == want;
        "~":  return d <= tol;
        "<=": return got <= want;
        ">=": return got >= want;
        "<":  return got < want;
        ">":  return got > want;
        "!=": return got != want;
        default: return 0;
      endcase
    endfunction

    protected task exec(dv_vec_line l);
      real    v, ret;
      bit     has_ret;
      string  op = l.op();
      case (op)
        "clause": m_clause = l.arg(1);  // [vec.clause]
        "error":  ;
        "at": begin  // [vec.at]
          longint t = l.i64(1);
          if (t > m_lib.now()) #(t - m_lib.now());
        end
        "query": begin  // [vec.query]
          string sts = l.arg(2), st = "";
          for (int i = 0; i <= sts.len(); i++)
            if (i == sts.len() || sts[i] == ",") begin
              if (m_lib.stat(l.arg(1), st, v)) put(l, l.arg(1), st, v);
              else put_missing(l, l.arg(1), st);
              st = "";
            end else st = {st, string'(sts[i])};
        end
        "expect": begin  // [vec.expect]
          n_chk++;
          if (!m_lib.stat(l.arg(1), l.arg(2), v)) begin
            put_missing(l, l.arg(1), l.arg(2));
            fail(l, {l.arg(1), " ", l.arg(2), ": no such metric or stat"});
          end else begin
            put(l, l.arg(1), l.arg(2), v);
            if (!compare(v, l.arg(3), l.r(4), l.n() > 5 ? l.r(5) : 0))
              fail(l, $sformatf("%s %s = %.10g, expected %s %s %s", l.arg(1), l.arg(2), v, l.arg(3), l.arg(4),
                                l.arg(5)));
            else if (verbose) $display("PASS line %0d [%s] %s %s", l.no, m_clause, l.arg(1), l.arg(2));
          end
        end
        default: begin  // [vec.op]
          if (!m_lib.op(l, ret, has_ret)) begin
            n_chk++;
            fail(l, {"unknown operation '", op, "'"});
          end else begin
            if (has_ret) put(l, l.arg(1), {"ret:", op}, ret);
            if (l.has_ret) begin
              n_chk++;
              if (!has_ret || ret != l.ret) fail(l, $sformatf("%s returned %.10g, expected %.10g", op, ret, l.ret));
            end
          end
        end
      endcase
    endtask
  endclass
endpackage
