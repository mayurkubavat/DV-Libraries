#!/usr/bin/env python3
"""Unit tests of the testkit's Python tools against their CONTRACT clauses.

    python3 -m unittest discover -s tests -p 'test_*.py'      (make pytest)

Each assertion message cites the clause it checks, for dv_spec.py.
"""
import contextlib
import io
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "tools"))

import dv_docs  # noqa: E402
import dv_spec  # noqa: E402
import dv_xcheck  # noqa: E402


def br(text):
    """Fixture text with <<id>> written for [id] (keeps fixture ids out of dv_spec's citations)."""
    return text.replace("<<", "[").replace(">>", "]")


class Tmp(unittest.TestCase):
    """Base: a temp dir, a file writer and a quiet tool runner."""

    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()

    def tearDown(self):
        self.dir.cleanup()

    def put(self, name, text):
        """Write text to name in the temp dir; return its path."""
        p = os.path.join(self.dir.name, name)
        with open(p, "w") as f:
            f.write(br(text))
        return p

    def run_tool(self, fn, argv):
        """(exit status, stdout) of fn(argv)."""
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rc = fn(argv)
        return rc, out.getvalue()


class XcheckTest(Tmp):
    """dv_xcheck.py."""

    def xc(self, impl, model, rules=None):
        """Run dv_xcheck on two results texts (and a rules text)."""
        argv = [self.put("i.txt", impl), self.put("m.txt", model), "--name", "t"]
        if rules is not None:
            argv += ["--rules", self.put("r.rules", rules)]
        return self.run_tool(dv_xcheck.main, argv)

    def test_keys(self):
        rc, out = self.xc("1 k o s 1\n2 k o s 2\n", "1 k o s 1\n")
        self.assertEqual(rc, 1, "[xcheck.keys] a key in one file only is a mismatch")
        self.assertIn("no value from the model", out, "[xcheck.keys] names the side without the value")
        rc, _ = self.xc("1 k o s 1\nnot a results line\n", "1 k o s 1\n")
        self.assertEqual(rc, 0, "[xcheck.keys] lines without 5 fields are ignored")

    def test_missing(self):
        self.assertEqual(self.xc("3 - o s missing\n", "3 - o s missing\n")[0], 0, "[xcheck.missing] missing on both sides agrees")
        self.assertEqual(self.xc("3 - o s missing\n", "3 k o s 0\n")[0], 1, "[xcheck.missing] missing on one side is a mismatch")

    def test_rules(self):
        self.assertEqual(self.xc("1 k o s 1.0000000001\n", "1 k o s 1\n")[0], 0, "[xcheck.rules] default rel 1e-9 passes")
        self.assertEqual(self.xc("1 k o s 1.00001\n", "1 k o s 1\n")[0], 1, "[xcheck.rules] default rel 1e-9 fails")
        self.assertEqual(self.xc("1 k o s 1.5\n", "1 k o s 1\n", "k s abs 0.5\n")[0], 0, "[xcheck.rules] abs: d <= arg")
        self.assertEqual(self.xc("1 k o s 1.6\n", "1 k o s 1\n", "k s abs 0.5\n")[0], 1, "[xcheck.rules] abs: d > arg")
        self.assertEqual(self.xc("1 k o s 0.1\n", "1 k o s 0\n", "k s rel 0.1\n")[0], 0, "[xcheck.rules] rel uses max(1, |model|)")
        self.assertEqual(self.xc("1 h o p50 101\n", "1 h o p50 100\n", "h p* hdr 7\n")[0], 1, "[xcheck.rules] hdr is exact below 2^arg")
        self.assertEqual(self.xc("1 h o p50 1001\n", "1 h o p50 1000\n", "h p* hdr 7\n")[0], 0, "[xcheck.rules] hdr bound above 2^arg")
        self.assertEqual(self.xc("1 h o p50 1020\n", "1 h o p50 1000\n", "h p* hdr 7\n")[0], 1, "[xcheck.rules] hdr bound |model|*2^(1-arg)")
        rules = "k s abs 10\nk s abs 0\n"
        self.assertEqual(self.xc("1 k o s 5\n", "1 k o s 0\n", rules)[0], 0, "[xcheck.rules] the first matching rule wins")
        self.assertEqual(self.xc("1 x o s 5\n", "1 k o s 0\n", "x s abs 10\n")[0], 1, "[xcheck.rules] the kind is the model's")
        with self.assertRaises(SystemExit, msg="[xcheck.rules] a malformed rule stops the tool"):
            self.xc("1 k o s 1\n", "1 k o s 1\n", "k s near 3\n")

    def test_exit(self):
        rc, out = self.xc("1 k o s 1\n", "1 k o s 1\n")
        self.assertEqual((rc, out.strip()), (0, "XCHECK t PASSED (1 values, 0 mismatches)"), "[xcheck.exit] pass line")
        impl = "".join(f"{i} k o s 1\n" for i in range(30))
        model = "".join(f"{i} k o s 2\n" for i in range(30))
        rc, out = self.xc(impl, model)
        self.assertEqual(rc, 1, "[xcheck.exit] exit 1 on a mismatch")
        self.assertEqual(out.count("MISMATCH"), 20, "[xcheck.exit] at most --max-report mismatch lines")
        self.assertIn("XCHECK t FAILED (30 values, 30 mismatches)", out, "[xcheck.exit] fail line")


class SpecTest(Tmp):
    """dv_spec.py."""

    SPEC = (
        "// header\n"
        "//   * <<a.one>> first clause\n"
        "//     continues here\n"
        "//   * <<a.two>> second\n"
        "//\n"
        "//   <<a.three>> no star\n"
        "#   * <<b.hash>> in a hash comment\n"
        '"""\n'
        "  * <<b.doc>> in a docstring\n"
        "    more text\n"
        '"""\n'
        "x = '<<b.not>>'  # not a bullet\n"
    )

    def test_clause(self):
        c = dv_spec.clauses([self.put("s.sv", self.SPEC)])
        self.assertEqual(sorted(c), ["a.one", "a.three", "a.two", "b.doc", "b.hash"], "[spec.clause] every bullet form")
        self.assertEqual(c["a.one"][1], "first clause continues here", "[spec.clause] continuation lines join")
        self.assertEqual(c["b.doc"][1], "in a docstring more text", "[spec.clause] docstring continuation")
        with self.assertRaises(SystemExit, msg="[spec.clause] an id defined twice is an error"):
            dv_spec.clauses([self.put("d.sv", "// * <<a.one>> x\n// * <<a.one>> y\n")])

    def spec(self, model="", vec="", tests="", waivers=None):
        """Run dv_spec on SPEC with the given model, vector, test and waiver texts."""
        argv = ["--spec", self.put("s.sv", self.SPEC), "--model", self.put("m.h", model),
                "--vectors", self.put("v.vec", vec), "--tests", self.put("t.sv", tests)]
        if waivers is not None:
            argv += ["--waivers", self.put("w.txt", waivers)]
        return self.run_tool(dv_spec.main, argv)

    ALL_TESTS = "<<a.one>> <<a.two>> <<a.three>> <<b.hash>> <<b.doc>>"

    def test_cite_and_status(self):
        rc, out = self.spec(tests=self.ALL_TESTS)
        self.assertEqual(rc, 0, "[spec.cite] tests cite [id]: " + out)
        self.assertIn("5 clauses: 5 checked, 0 waived, 0 problems", out, "[spec.exit] summary")
        rc, out = self.spec(vec="clause a.one\n", tests="<<a.two>> <<a.three>> <<b.hash>> <<b.doc>>")
        self.assertEqual(rc, 1, "[spec.status] a vector without a model citation fails")
        self.assertIn(br("<<a.one>> model missing"), out, "[spec.status] MODEL MISSING")
        rc, _ = self.spec(model="// <<a.one>>", vec="clause a.one\n", tests="<<a.two>> <<a.three>> <<b.hash>> <<b.doc>>")
        self.assertEqual(rc, 0, "[spec.cite] vectors cite with 'clause id', the model with [id]")
        rc, out = self.spec(tests="<<a.one>> <<a.two>> <<a.three>> <<b.hash>>")
        self.assertIn(br("<<b.doc>> unchecked"), out, "[spec.status] UNCHECKED")
        rc, out = self.spec(tests="<<a.one>> <<a.two>> <<a.three>> <<b.hash>>", waivers="b.doc needs a system test\n")
        self.assertEqual(rc, 0, "[spec.status] a waiver covers an unchecked clause")
        self.assertIn("1 waived", out, "[spec.status] waived count")

    def test_unknown(self):
        rc, out = self.spec(tests=self.ALL_TESTS + " <<a.nope>>")
        self.assertEqual(rc, 1, "[spec.unknown] citing a missing id fails")
        self.assertIn("not a clause", out, "[spec.unknown] message")
        rc, _ = self.spec(tests=self.ALL_TESTS, waivers="zz.top reason\n")
        self.assertEqual(rc, 1, "[spec.unknown] waiving a missing id fails")

    def test_exit(self):
        out_md = os.path.join(self.dir.name, "trace.md")
        argv = ["--spec", self.put("s.sv", self.SPEC), "--tests", self.put("t.sv", self.ALL_TESTS), "--out", out_md]
        rc, out = self.run_tool(dv_spec.main, argv)
        self.assertTrue(out.strip().startswith("SPEC PASSED"), "[spec.exit] PASSED line")
        with open(out_md) as f:
            self.assertIn("| `a.one` |", f.read(), "[spec.exit] --out writes the matrix")


class DocsTest(Tmp):
    """dv_docs.py."""

    def gaps(self, name, text, contract=False):
        """(exit status, names reported without a docstring) for one file."""
        p = self.put(name, text)
        argv = ["--src", p] + (["--contract", p] if contract else [])
        rc, out = self.run_tool(dv_docs.main, argv)
        return rc, [ln.split()[3].rstrip(":") for ln in out.splitlines() if ln.endswith("no docstring")], out

    def test_sv(self):
        sv = (
            "package p;\n"
            "  // documented\n"
            "  class a;\n"
            "    function void f(); endfunction\n"
            "    // g and the one-liners right below it\n"
            "    function int g(); return 1; endfunction\n"
            "    function int h(); return 2; endfunction\n"
            "\n"
            "    function int k(); return 3; endfunction\n"
            "    local function void hid(); endfunction\n"
            "    protected function void pro(); endfunction\n"
            "    function void m_priv(); endfunction\n"
            "    task t(); endtask  // trailing\n"
            "  endclass\n"
            '  import "DPI-C" function int raw(int x);\n'
            "  function automatic int top(); return 0; endfunction\n"
            "endpackage\n"
            "module mm; endmodule\n"
        )
        rc, names, _ = self.gaps("x.sv", sv)
        self.assertEqual(sorted(names), ["a::f", "a::k", "mm", "top"], "[docs.api] [docs.doc] [docs.group] SV gaps")
        self.assertEqual(rc, 1, "[docs.exit] exit 1 on a gap")

    def test_c_cpp(self):
        c = "// doc\nDV_API int a(void) { return 0; }\nDV_API int b(void) { return 1; }\n\nDV_API int c(void) {\n  return 2;\n}\nstatic int d(void) { return 3; }\n"
        self.assertEqual(self.gaps("x.c", c)[1], ["c"], "[docs.api] C: DV_API only, grouped one-liners")
        cpp = (
            "namespace n {\n"
            "// documented\n"
            "struct s {\n"
            "  int f() const { return 1; }\n"
            "  void g() override {}\n"
            "  ~s() = default;\n"
            " private:\n"
            "  void hidden() {}\n"
            "};\n"
            "inline int free_fn() { return 0; }\n"
            "}  // namespace n\n"
            "namespace {\n"
            "int local_fn() { return 0; }\n"
            "}\n"
        )
        self.assertEqual(sorted(self.gaps("x.h", cpp)[1]), ["free_fn", "s::f"],
                         "[docs.api] C++: public members and free functions; no overrides, destructors, private or anonymous")

    def test_cpp_wrapped(self):
        cpp = (
            "struct i {\n"
            "  // creation\n"
            "  virtual bool a(int x,\n"
            "                 int y) = 0;\n"
            "  virtual bool b() = 0;\n"
            "  virtual bool c(int x,\n"
            "                 int y) {\n"
            "    return x < y;\n"
            "  }\n"
            "  virtual bool d() = 0;\n"
            "};\n"
            "// doc\n"
            "struct m : i {\n"
            "  // doc\n"
            "  m(int v)\n"
            "      : i(), k(v) {}\n"
            "  bool c(int x,\n"
            "         int y) override {\n"
            "    return x > y;\n"
            "  }\n"
            "  int k;\n"
            "};\n"
        )
        self.assertEqual(sorted(self.gaps("w.h", cpp)[1]), ["i", "i::d"],
                         "[docs.group] [docs.api] wrapped C++ declarations: a run continues past a wrapped "
                         "one-liner, not past a body; override and initializer lists found on later lines")

    def test_py_and_contract(self):
        py = '"""module doc"""\ndef a():\n    """doc"""\ndef b():\n    pass\ndef _c():\n    pass\nclass K:\n    def m(self):\n        pass\n'
        self.assertEqual(sorted(self.gaps("x.py", py)[1]), ["K", "K.m", "b"], "[docs.api] [docs.doc] Python needs docstrings")
        rc, names, out = self.gaps("y.py", '"""module doc"""\n', contract=True)
        self.assertEqual((rc, names), (1, []), "[docs.contract] a --contract file without CONTRACT fails")
        self.assertIn("no CONTRACT section", out, "[docs.contract] message")
        rc, _, out = self.gaps("z.py", '"""module doc\n\nCONTRACT\n  * <<z.a>> x\n"""\n', contract=True)
        self.assertEqual(rc, 0, "[docs.exit] exit 0 without gaps")
        self.assertIn("DOCS PASSED (1 public APIs in 1 files, 0 problems)", out, "[docs.exit] summary line")


if __name__ == "__main__":
    unittest.main()
