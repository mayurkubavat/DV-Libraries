// dv_vec.h - test-vector runner for C++ / SystemC reference models.
//
// A test vector (.vec) is a library-neutral list of API calls with
// timestamps and checks. The same file runs on the SV implementation
// (sv/dv_vec_pkg.sv) and on the library's reference model (this header), and
// both write a results file that tools/dv_xcheck.py compares. Format:
// dv_testkit/README.md. The library supplies one class derived from
// dv_vec::lib that executes its own operations and reads its own stats.
//
// Header only, C++17, no SystemC dependency: the time hooks let a SystemC
// driver advance sc_time while a plain C++ driver just keeps a counter.
//
// dv_vec CONTRACT (both runners: this header and sv/dv_vec_pkg.sv)
//   * [vec.tokens] A vector line is whitespace-separated tokens; "#" starts
//     a comment to the end of the line; a line with no tokens is skipped
//     but still counted, so line numbers are the file's. A token "@t" gives
//     the line an explicit time t; "=> v" gives it an expected return
//     value v (a decimal real, or an integer in "0x" hex). Neither is an
//     argument.
//   * [vec.int] Integer arguments and "@t" are decimal (optional "-") or
//     "0x" hex, never octal ("010" is ten).
//   * [vec.clause] "clause <id>" names the clause of the checks after it;
//     every failure prints that id ("-" before the first clause).
//   * [vec.at] "at <t>" advances the time to t when t is later than now(),
//     else does nothing.
//   * [vec.op] Any other line is a library op. An op the library does not
//     know is a failure. A value the op returns is recorded as stat
//     "ret:<op>" of object arg(1); with "=> v" the op must return exactly
//     v, else a failure.
//   * [vec.error] A line followed by "error [text]" must report at least
//     one error, containing text when given (one token). Any other line
//     must report none: each error it reports is a failure.
//   * [vec.record] After "errors record", a line not followed by "error"
//     reports no failure for its errors; their count, when not 0, is
//     recorded as stat "errors" of object "-". "errors check" (any other
//     word) goes back to failing on them.
//   * [vec.expect] "expect <obj> <stat> <op> <v> [tol]" reads the stat and
//     records it. op is == ~ <= >= < > or !=; "~" passes when |got - v| <=
//     tol (0 when absent); another op fails. A stat that does not exist
//     fails and is recorded as missing.
//   * [vec.query] "query <obj> <s1>,<s2>,..." records each stat, or missing;
//     it never fails.
//   * [vec.results] The results file has one line per recorded value,
//     "<line> <kind> <obj> <stat> <value>" (%.17g, kind from the library,
//     "-" if none) or "<line> - <obj> <stat> missing". The run prints one
//     "FAIL line <n> [<clause>] <what>" per failure and then "VEC <file>
//     PASSED (<n> checks)" or "VEC <file> FAILED (<bad> of <n> checks)";
//     run() returns the failure count. A vector that cannot be read fails
//     with 1.
//   * [vec.count] Checks counted: each expect, each "=> v", each line
//     followed by "error", each line that reports unexpected errors, each
//     unknown op.
#pragma once
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>

namespace dv_vec {

// One parsed vector line [vec.tokens].
struct line {
  int no = 0;
  std::vector<std::string> tok;   // whitespace separated, comment stripped
  int64_t at = -1;                // "@t" token: explicit time, else -1 (now)
  bool has_ret = false;           // "=> v" token: expected return value
  double ret = 0;
  // The op (first token), the token count, and token i ("" past the end).
  const std::string& op() const { return tok[0]; }
  size_t n() const { return tok.size(); }
  const std::string& arg(size_t i) const {
    static const std::string none;
    return i < tok.size() ? tok[i] : none;
  }
  // Integers are decimal, or hex with "0x" (never octal), on both runners.
  static bool hex(const std::string& s) { return s.size() > 2 && s[0] == '0' && (s[1] == 'x' || s[1] == 'X'); }
  // Token i as a signed / unsigned 64-bit integer, or as a double.
  int64_t i64(size_t i) const { return (int64_t)u64(i); }
  // Token i as an unsigned integer (two's complement for "-n") [vec.int].
  uint64_t u64(size_t i) const { return to_u64(arg(i)); }
  // Integer text: "0x" hex, else decimal with optional "-" [vec.int].
  static uint64_t to_u64(const std::string& s) {
    if (hex(s)) return std::strtoull(s.c_str() + 2, nullptr, 16);
    if (!s.empty() && s[0] == '-') return (uint64_t)std::strtoll(s.c_str(), nullptr, 10);
    return std::strtoull(s.c_str(), nullptr, 10);
  }
  // Token i as a double (strtod).
  double real(size_t i) const { return std::strtod(arg(i).c_str(), nullptr); }
};

// Reads a vector file into its non-empty lines; err is set when the file
// cannot be opened [vec.tokens].
inline std::vector<line> load(const std::string& path, std::string& err) {
  std::vector<line> out;
  std::ifstream f(path);
  if (!f) {
    err = "cannot open " + path;
    return out;
  }
  std::string s;
  int no = 0;
  while (std::getline(f, s)) {
    no++;
    auto h = s.find('#');
    if (h != std::string::npos) s.resize(h);
    std::istringstream is(s);
    line l;
    l.no = no;
    std::string t;
    while (is >> t) {
      if (t[0] == '@' && t.size() > 1) l.at = (int64_t)line::to_u64(t.substr(1));  // [vec.int]
      else if (t == "=>") {
        std::string v;
        if (is >> v) {
          l.has_ret = true;
          l.ret = std::strtod(v.c_str(), nullptr);
        }
      } else l.tok.push_back(t);
    }
    if (!l.tok.empty()) out.push_back(l);
  }
  return out;
}

// What a library model implements: its ops, its stats, and a time base.
class lib {
 public:
  virtual ~lib() = default;
  // Execute one operation. Return false for an unknown op. Set 'ret' (and
  // has_ret) when the operation returns a value; call error() for misuse.
  virtual bool op(const line& l, double& ret, bool& has_ret) = 0;
  // Read one stat. Return false when the metric or stat does not exist.
  virtual bool stat(const std::string& obj, const std::string& st, double& v) = 0;
  // Kind of an object, for the comparator's tolerance rules ("-" if none).
  virtual std::string kind(const std::string& obj) = 0;
  // Time: now() and advance_to(t) (t >= now()). Plain C++ keeps a counter;
  // a SystemC driver waits.
  virtual int64_t now() = 0;
  virtual void advance_to(int64_t t) = 0;

  std::vector<std::string> errors;  // misuse reported since the last op
  // Reports one misuse of the library by the current line [vec.error].
  void error(const std::string& m) { errors.push_back(m); }
};

// Runs a vector on a lib, checks "expect"/"error"/"=>" lines and writes the
// results file. Returns the number of failures (a missing file counts 1).
class runner {
 public:
  // vec = the .vec file, results = the results file ("" = none); verbose
  // also prints each passing expect.
  runner(lib& l, const std::string& vec, const std::string& results, bool verbose = false)
      : m_lib(l), m_vec(vec), m_res(results), m_verbose(verbose) {}

  // Runs every line in order; returns the failures [vec.results].
  int run() {
    std::string err;
    auto lines = load(m_vec, err);
    if (!err.empty()) {
      std::printf("VEC %s FAILED (%s)\n", m_vec.c_str(), err.c_str());
      return 1;
    }
    m_out = m_res.empty() ? nullptr : std::fopen(m_res.c_str(), "w");
    for (size_t i = 0; i < lines.size(); i++) {
      const line& l = lines[i];
      const bool want_err = i + 1 < lines.size() && lines[i + 1].op() == "error";
      if (l.op() == "errors") {  // "errors record": count them instead of failing
        m_record = l.arg(1) == "record";
        continue;
      }
      exec(l);
      if (l.op() == "error") continue;
      if (m_record && !want_err) {
        if (!m_lib.errors.empty()) put(l, "-", "errors", (double)m_lib.errors.size());
      } else if (want_err) {
        n_chk++;
        if (m_lib.errors.empty()) fail(l, "expected an error, none was reported");
        else if (lines[i + 1].n() > 1 && !has_text(m_lib.errors, lines[i + 1].arg(1)))
          fail(l, "expected an error containing '" + lines[i + 1].arg(1) + "', got: " + m_lib.errors[0]);
      } else if (!m_lib.errors.empty()) {
        n_chk++;
        for (auto& e : m_lib.errors) fail(l, "unexpected error: " + e);
      }
      m_lib.errors.clear();
    }
    if (m_out) std::fclose(m_out);
    if (n_bad == 0) std::printf("VEC %s PASSED (%d checks)\n", m_vec.c_str(), n_chk);
    else std::printf("VEC %s FAILED (%d of %d checks)\n", m_vec.c_str(), n_bad, n_chk);
    return n_bad;
  }

  int n_chk = 0, n_bad = 0;

 private:
  bool m_record = false;
  static bool has_text(const std::vector<std::string>& es, const std::string& t) {
    for (auto& e : es)
      if (e.find(t) != std::string::npos) return true;
    return false;
  }
  void put(const line& l, const std::string& obj, const std::string& st, double v) {
    if (m_out) std::fprintf(m_out, "%d %s %s %s %.17g\n", l.no, m_lib.kind(obj).c_str(), obj.c_str(), st.c_str(), v);
  }
  void put_missing(const line& l, const std::string& obj, const std::string& st) {
    if (m_out) std::fprintf(m_out, "%d - %s %s missing\n", l.no, obj.c_str(), st.c_str());
  }
  void fail(const line& l, const std::string& what) {
    n_bad++;
    std::printf("FAIL line %d [%s] %s\n", l.no, m_clause.c_str(), what.c_str());
  }
  static bool compare(double got, const std::string& op, double want, double tol) {
    if (op == "==") return got == want;
    if (op == "~") return std::fabs(got - want) <= tol;
    if (op == "<=") return got <= want;
    if (op == ">=") return got >= want;
    if (op == "<") return got < want;
    if (op == ">") return got > want;
    if (op == "!=") return got != want;
    return false;
  }

  void exec(const line& l) {
    const std::string& op = l.op();
    if (op == "clause") {
      m_clause = l.arg(1);
      return;
    }
    if (op == "error") return;  // handled after the previous line
    if (op == "at") {
      int64_t t = l.i64(1);
      if (t > m_lib.now()) m_lib.advance_to(t);
      return;
    }
    if (op == "query") {  // query <obj> <stat>[,<stat>...]
      std::stringstream ss(l.arg(2));
      std::string st;
      while (std::getline(ss, st, ',')) {
        double v;
        if (m_lib.stat(l.arg(1), st, v)) put(l, l.arg(1), st, v);
        else put_missing(l, l.arg(1), st);
      }
      return;
    }
    if (op == "expect") {  // expect <obj> <stat> <op> <value> [tol]
      double v = 0;
      n_chk++;
      if (!m_lib.stat(l.arg(1), l.arg(2), v)) {
        put_missing(l, l.arg(1), l.arg(2));
        fail(l, l.arg(1) + " " + l.arg(2) + ": no such metric or stat");
        return;
      }
      put(l, l.arg(1), l.arg(2), v);
      if (!compare(v, l.arg(3), l.real(4), l.n() > 5 ? l.real(5) : 0)) {
        char b[256];
        std::snprintf(b, sizeof b, "%s %s = %.10g, expected %s %s %s", l.arg(1).c_str(), l.arg(2).c_str(), v,
                      l.arg(3).c_str(), l.arg(4).c_str(), l.n() > 5 ? l.arg(5).c_str() : "");
        fail(l, b);
      } else if (m_verbose) {
        std::printf("PASS line %d [%s] %s %s\n", l.no, m_clause.c_str(), l.arg(1).c_str(), l.arg(2).c_str());
      }
      return;
    }
    double ret = 0;
    bool has_ret = false;
    if (!m_lib.op(l, ret, has_ret)) {
      n_chk++;
      fail(l, "unknown operation '" + op + "'");
      return;
    }
    if (has_ret) put(l, l.arg(1), "ret:" + op, ret);
    if (l.has_ret) {
      n_chk++;
      if (!has_ret || ret != l.ret) {
        char b[160];
        std::snprintf(b, sizeof b, "%s returned %.10g, expected %.10g", op.c_str(), ret, l.ret);
        fail(l, b);
      }
    }
  }

  lib& m_lib;
  std::string m_vec, m_res, m_clause = "-";
  bool m_verbose;
  FILE* m_out = nullptr;
};

}  // namespace dv_vec
