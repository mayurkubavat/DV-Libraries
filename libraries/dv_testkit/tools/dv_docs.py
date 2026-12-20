#!/usr/bin/env python3
"""dv_docs.py - every public API of a DV library has a docstring.

The code is the specification, so a testbench author must be able to read
what each call does where it is declared. This tool lists the public API of
the given source files and fails when any of it has no docstring.

    dv_docs.py --src sv/*.sv c/*.c model/*.h model/*.cpp tools/*.py \\
               --contract sv/dv_cfg_pkg.sv --out build/docs.md

CONTRACT
  * [docs.api] Public API per language:
    SV       every class, module and interface, and every function and task
             that is not local, protected or a DPI import, in a class or at
             package level (a class's new() included);
    C        every DV_API function definition (the DPI entry points);
    C/C++    in headers and .cpp: every struct/class and function at
             namespace level, and every member function in a public section,
             except overrides (documented where the base declares them),
             destructors, and
             anything in an anonymous namespace (file-local);
    Python   the module, and every top-level function and class (and its
             methods) whose name does not start with "_".
    Names starting with "m_" or "_" are private by convention and skipped.
  * [docs.doc] A declaration is documented when a comment ends on the line
    directly above it (lines of `ifdef/`endif/template<> in between are
    skipped) or a comment trails its first line; Python needs a docstring.
  * [docs.group] One comment may document a run of one-line declarations:
    the comment documents the first, and each following declaration that
    starts on the very next line (no blank line, no other code in between)
    is documented by it too. A C++ parameter list may wrap onto more lines;
    the run continues after its last line when the declaration ends in ';'
    or a body closed on that line.
  * [docs.contract] Every file given with --contract must contain a
    "CONTRACT" section (the clause list of dv_spec.py).
  * [docs.exit] Prints one "DOCS <file>:<line> <kind> <name>: no docstring"
    per gap and one "DOCS PASSED|FAILED (...)" summary; exit 1 on a gap or
    a missing CONTRACT, else 0. --out writes the per-file table.
"""
import argparse
import ast
import os
import re
import sys

SKIP_ABOVE = re.compile(r"^\s*(`(ifdef|ifndef|else|elsif|endif|define)\b|template\s*<|\[\[)")


def is_comment(s):
    """1 when line s is (part of) a comment."""
    s = s.strip()
    return s.startswith(("//", "/*", "*")) or s.endswith("*/")


def documented(lines, i, prev_doc_one_liner):
    """Rules docs.doc / docs.group for the declaration starting at line i."""
    j = i - 1
    while j >= 0 and SKIP_ABOVE.match(lines[j]):
        j -= 1
    if j >= 0 and is_comment(lines[j]):
        return True
    code = lines[i].split('"')
    if "//" in lines[i] and "//" in "".join(code[0::2]):  # trailing comment outside a string
        return True
    if "/*" in lines[i]:
        return True
    return prev_doc_one_liner == i - 1


# ---------------------------------------------------------------- SV
SV_DECL = re.compile(
    r"^\s*(?:(?:virtual|static|pure|extern)\s+)*(function|task)\s+(?:automatic\s+)?"
    r"(?:.*?\s)??(\w+)\s*(?:\(|;)")
SV_CLASS = re.compile(r"^\s*(?:virtual\s+|interface\s+)?class\s+(\w+)")
SV_UNIT = re.compile(r"^\s*(module|interface)\s+(?:automatic\s+)?(\w+)")
SV_END_UNIT = re.compile(r"^\s*(endmodule|endinterface)\b")


def sv_apis(lines):
    """[(line index, kind, name, documented)] of the public SV API in lines."""
    out = []
    cls = None
    in_unit = 0
    in_body = None  # inside a function/task body: skip nested decls
    prev = -10
    for i, ln in enumerate(lines):
        s = ln.strip()
        if not s or s.startswith("//"):
            continue
        if in_body:
            if re.search(r"\bend%s\b" % in_body, ln.split("//")[0]):
                in_body = None
            continue
        m = SV_CLASS.match(ln)
        if m:
            cls = m.group(1)
            out.append((i, "class", cls, documented(lines, i, -10)))
            prev = -10
            continue
        if re.match(r"^\s*endclass\b", ln):
            cls = None
            continue
        m = SV_UNIT.match(ln)
        if m:
            in_unit += 1
            out.append((i, m.group(1), m.group(2), documented(lines, i, -10)))
            continue
        if SV_END_UNIT.match(ln):
            in_unit -= 1
            continue
        if 'import "DPI' in ln or re.match(r"^\s*(local|protected)\b", ln):
            prev = -10
            m = SV_DECL.match(re.sub(r"^\s*(local|protected)\s+", "", ln))
            if m and not re.search(r"\bend%s\b" % m.group(1), ln) and not ln.rstrip().endswith(";") and 'import "DPI' not in ln:
                in_body = m.group(1)
            continue
        m = SV_DECL.match(ln)
        if not m:
            continue
        kind, name = m.group(1), m.group(2)
        one = bool(re.search(r"\bend%s\b" % kind, ln.split("//")[0])) or bool(re.search(r"\b(pure|extern)\b", ln))
        if not one:
            in_body = kind
        if name.startswith(("m_", "_")):
            prev = -10
            continue
        doc = documented(lines, i, prev)
        out.append((i, kind, f"{cls}::{name}" if cls else name, doc))
        prev = i if (one and doc) else -10
    return out


# ---------------------------------------------------------------- C (DPI entry points)
C_API = re.compile(r"^DV_API\s+[\w\s\*]+?\b(\w+)\s*\(")


def c_apis(lines):
    """[(line index, kind, name, documented)] of the DV_API functions in lines."""
    out = []
    prev = -10
    for i, ln in enumerate(lines):
        m = C_API.match(ln)
        if not m:
            continue
        doc = documented(lines, i, prev)
        out.append((i, "dpi", m.group(1), doc))
        one = ln.rstrip().endswith("}") and ln.count("{") == ln.count("}")
        prev = i if (one and doc) else -10
    return out


# ---------------------------------------------------------------- C++
CPP_TYPE = re.compile(r"^\s*(?:template\s*<.*>\s*)?(struct|class)\s+(\w+)\b(?!.*;\s*$)")
CPP_FN = re.compile(
    r"^\s*(?:(?:static|inline|virtual|explicit|constexpr|friend)\s+)*"
    r"(?:[\w:<>,\*&]+(?:\s+[\w:<>,\*&]+)*\s+[\*&]*)?(~?\w+|operator\S+)\s*\(")
CPP_NOT = {"if", "for", "while", "switch", "return", "else", "catch", "sizeof", "do", "SC_CTOR",
           "SC_MODULE", "SC_HAS_PROCESS", "throw", "delete", "new", "static_assert", "decltype", "defined"}


def strip_strings(s):
    """s with the contents of string and char literals removed."""
    return re.sub(r'"(\\.|[^"\\])*"', '""', re.sub(r"'(\\.|[^'\\])'", "''", s))


def cpp_join(lines, i, code, most=8):
    """(text, last line) of the declaration starting at line i, its parameter
    list completed by joining the following lines until the parentheses
    balance (at most 'most' lines)."""
    full = code
    j = i
    while full.count("(") > full.count(")") and j + 1 < len(lines) and j - i < most:
        j += 1
        full += " " + strip_strings(lines[j].split("//")[0]).strip()
    return full, j


def cpp_apis(lines):
    """[(line index, kind, name, documented)] of the public C/C++ API in lines."""
    out = []
    depth = 0
    scopes = []  # (name, inner_depth, access, kind)
    prev = -10
    pending_type = None
    in_block_comment = False
    cont = -1  # last line of a wrapped declaration already handled
    for i, raw in enumerate(lines):
        ln = raw
        if in_block_comment:
            if "*/" in ln:
                in_block_comment = False
                ln = ln.split("*/", 1)[1]
            else:
                continue
        if "/*" in ln and "*/" not in ln.split("/*", 1)[1]:
            in_block_comment = True
            ln = ln.split("/*", 1)[0]
        code = strip_strings(ln.split("//")[0])
        st = code.strip()
        top = scopes[-1] if scopes else None
        here = top[1] if top else 0
        at_decl_level = depth == here
        public = top is None or top[2] in ("public", "ns")
        if st.startswith("#") or not st or i <= cont:
            pass
        elif at_decl_level:
            if re.match(r"^(public|private|protected)\s*:", st) and top:
                scopes[-1] = (top[0], top[1], st.split(":")[0], top[3])
            elif re.match(r"^namespace\s*\{", st):
                pending_type = ("", "anon", "ns")  # anonymous namespace: file-local
            elif re.match(r"^namespace\b", st) or re.match(r'^extern\s+"C"', st):
                pending_type = ("", "ns", "ns")
            elif CPP_TYPE.match(code):
                mt = CPP_TYPE.match(code)
                name = mt.group(2)
                if public and not name.startswith(("_", "m_")):
                    out.append((i, mt.group(1), name, documented(lines, i, -10)))
                pending_type = (name, "public" if mt.group(1) == "struct" else "private", mt.group(1))
                prev = -10
            elif st.startswith(":"):
                pass  # constructor initializer list
            else:
                full, last = cpp_join(lines, i, code)
                cont = last
                mf = CPP_FN.match(code)
                if mf and (re.search(r"\boverride\b", full) or mf.group(1).startswith("~")):
                    prev = -10  # documented where it is declared (the interface)
                elif mf and mf.group(1) not in CPP_NOT and "=" not in code.split("(")[0] and public:
                    name = mf.group(1)
                    owner = top[0] if top and top[0] else ""
                    if not name.startswith(("_", "m_")) and not code.lstrip().startswith(("return", "using", "typedef")):
                        doc = documented(lines, i, prev)
                        out.append((i, "fn", f"{owner}::{name}" if owner else name, doc))
                        one = full.count("{") and full.count("{") == full.count("}") or full.rstrip().endswith(";")
                        prev = last if (one and doc) else -10
                    else:
                        prev = -10
                elif st:
                    prev = -10
        opens, closes = code.count("{"), code.count("}")
        if pending_type and opens:
            scopes.append((pending_type[0], depth + 1, pending_type[1], pending_type[2]))
            pending_type = None
        elif pending_type and st.endswith(";"):
            pending_type = None
        depth += opens - closes
        while scopes and depth < scopes[-1][1]:
            scopes.pop()
    return out


# ---------------------------------------------------------------- Python
def py_apis(src, path):
    """[(line index, kind, name, has docstring)] of the public Python API in src."""
    out = []
    t = ast.parse(src)
    out.append((0, "module", os.path.basename(path), bool(ast.get_docstring(t))))
    for n in t.body:
        if isinstance(n, (ast.FunctionDef, ast.ClassDef)) and not n.name.startswith("_"):
            out.append((n.lineno - 1, "def" if isinstance(n, ast.FunctionDef) else "class", n.name, bool(ast.get_docstring(n))))
            if isinstance(n, ast.ClassDef):
                for m in n.body:
                    if isinstance(m, ast.FunctionDef) and not m.name.startswith("_"):
                        out.append((m.lineno - 1, "def", f"{n.name}.{m.name}", bool(ast.get_docstring(m))))
    return out


def apis(path):
    """(API list, source text) of a file, by its extension."""
    with open(path, errors="replace") as f:
        src = f.read()
    lines = src.split("\n")
    ext = os.path.splitext(path)[1]
    if ext in (".sv", ".svh"):
        return sv_apis(lines), src
    if ext == ".c":
        return c_apis(lines), src
    if ext in (".h", ".hpp", ".cpp", ".cc"):
        return cpp_apis(lines), src
    if ext == ".py":
        return py_apis(src, path), src
    return [], src


def main(argv=None):
    """Command line entry point; returns the exit status [docs.exit]."""
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--src", nargs="+", required=True, help="source files whose public API must be documented")
    ap.add_argument("--contract", nargs="*", default=[], help="files that must have a CONTRACT section")
    ap.add_argument("--out", help="write a markdown table per file")
    a = ap.parse_args(argv)
    errs, table, total = [], [], 0
    for p in a.src:
        rows, src = apis(p)
        total += len(rows)
        miss = [r for r in rows if not r[3]]
        for i, kind, name, _ in miss:
            errs.append(f"DOCS {p}:{i + 1} {kind} {name}: no docstring")
        table.append(f"| {p} | {len(rows)} | {len(miss)} | {'yes' if 'CONTRACT' in src else '-'} |")
    for p in a.contract:
        with open(p, errors="replace") as f:
            if "CONTRACT" not in f.read():
                errs.append(f"DOCS {p}: no CONTRACT section")
    summary = f"{total} public APIs in {len(a.src)} files, {len(errs)} problems"
    if a.out:
        with open(a.out, "w") as f:
            f.write("# API docstrings\n\n" + summary + "\n\n| file | APIs | no docstring | CONTRACT |\n|---|---|---|---|\n"
                    + "\n".join(table) + "\n")
    for e in errs:
        print(e)
    print(f"DOCS {'PASSED' if not errs else 'FAILED'} ({summary})")
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main())
