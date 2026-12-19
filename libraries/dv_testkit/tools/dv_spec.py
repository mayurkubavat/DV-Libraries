#!/usr/bin/env python3
"""dv_spec.py - spec clause traceability for a DV library.

The specification of a library is the CONTRACT text in its source headers
(the code is the specification). A clause that a test can check carries an
id in square brackets at the start of its bullet:

    //   * [<area>.<name>] Spans with the same key complete in FIFO order ...

Ids are <area>.<name>, lower case. This tool finds every clause and every
place that refers to one, and writes the traceability matrix:

    spec    the clause text (from --spec files)
    model   the reference model cites it ("[span.fifo]" in --model files)
    vector  a test vector checks it ("clause span.fifo" in --vectors files);
            a vector runs on the model AND the implementation
    sv      a unit test checks it ("[<id>]" in a check message, --tests files)

    dv_spec.py --spec sv/*.svh --model model/* --vectors spec/vectors/*.vec \\
               --tests tests/suite/*.svh --waivers spec/waivers.txt --out build/trace.md

Waivers: one '<id> <reason>' per line, for clauses only a clocked or
system test can check.

CONTRACT
  * [spec.clause] A clause is a bullet whose text starts with "[<id>]": in
    a "//" or "#" comment ("// * [id] ...", "// [id] ...") or a docstring
    ("* [id] ..."). Following lines with the same comment leader (or, in a
    docstring, any text) continue it, up to a blank line or the next
    bullet. An id defined twice is an error. Ids are <area>.<name>, lower
    case, digits and "_" allowed, more dots allowed in the name.
  * [spec.cite] --model and --tests files cite an id anywhere as "[id]";
    --vectors files cite it with a line "clause <id>".
  * [spec.status] A clause is ok when a vector or a test cites it and, if
    a vector does, the model cites it too (else MODEL MISSING). Cited by
    neither: waived when the waivers list it, else UNCHECKED.
  * [spec.unknown] A citation or waiver of an id that is not a clause is
    an error.
  * [spec.exit] Prints "SPEC <problem>" per problem, then "SPEC PASSED|FAILED
    (<n> clauses: <ok> checked, <w> waived, <p> problems)"; exit 1 when
    there is a problem. --out writes the matrix as markdown.
"""
import argparse
import re
import sys

ID = r"[a-z][a-z0-9_]*\.[a-z0-9_.]*[a-z0-9_]"
CLAUSE = re.compile(r"^\s*(//+|#+)?\s*(\*\s*)?\[(" + ID + r")\]\s*(.*)$")
CITE = re.compile(r"\[(" + ID + r")\]")
VEC = re.compile(r"^\s*clause\s+(" + ID + r")\b")


def read(path):
    """The lines of a text file (undecodable bytes replaced)."""
    with open(path, errors="replace") as f:
        return f.read().splitlines()


def clauses(files):
    """{id: (file:line, text)} of every clause in files (see [spec.clause])."""
    out = {}
    for p in files:
        lines = read(p)
        for i, ln in enumerate(lines):
            m = CLAUSE.match(ln)
            if not m:
                continue
            lead, star, cid = m.group(1) or "", m.group(2), m.group(3)
            if not lead and not star:  # bare "[id]" outside a comment or bullet
                continue
            text = [m.group(4).strip()]
            for nxt in lines[i + 1:]:  # bullet continuation lines
                s = nxt.strip()
                if lead:
                    if not s.startswith(lead[0]):
                        break
                    s = s.lstrip(lead[0]).strip()
                if s == "" or s.startswith(("*", "[", '"""')):
                    break
                text.append(s)
            if cid in out:
                sys.exit(f"{p}:{i + 1}: clause [{cid}] defined twice")
            out[cid] = (f"{p}:{i + 1}", " ".join(text))
    return out


def cites(files, pattern):
    """{id: [file:line, ...]} of citations: "[id]" (CITE) or "clause id" (VEC)."""
    out = {}
    for p in files:
        for i, ln in enumerate(read(p)):
            for m in pattern.finditer(ln) if pattern is CITE else [pattern.match(ln)]:
                if m:
                    out.setdefault(m.group(1), []).append(f"{p}:{i + 1}")
    return out


def main(argv=None):
    """Command line entry point; returns the exit status (see [spec.exit])."""
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--spec", nargs="+", required=True)
    ap.add_argument("--model", nargs="*", default=[])
    ap.add_argument("--vectors", nargs="*", default=[])
    ap.add_argument("--tests", nargs="*", default=[])
    ap.add_argument("--waivers")
    ap.add_argument("--out")
    a = ap.parse_args(argv)

    spec = clauses(a.spec)
    model = cites(a.model, CITE)
    vec = cites(a.vectors, VEC)
    sv = cites(a.tests, CITE)
    waived = {}
    if a.waivers:
        for ln in read(a.waivers):
            ln = ln.split("#", 1)[0].strip()
            if ln:
                k, _, why = ln.partition(" ")
                waived[k] = why.strip()

    errs = []
    for src, refs in (("model", model), ("vector", vec), ("test", sv), ("waiver", {k: ["waivers"] for k in waived})):
        for k, where in refs.items():
            if k not in spec:
                errs.append(f"{where[0]}: {src} refers to [{k}], which is not a clause")
    rows = []
    for k in sorted(spec):
        where, text = spec[k]
        m, v, t = len(model.get(k, [])), len(vec.get(k, [])), len(sv.get(k, []))
        status = "ok"
        if v == 0 and t == 0:
            status = "waived: " + waived[k] if k in waived else "UNCHECKED"
        elif v and not m:
            status = "MODEL MISSING"
        if status in ("UNCHECKED", "MODEL MISSING"):
            errs.append(f"{where}: [{k}] {status.lower()}")
        rows.append((k, text, m, v, t, status))

    n_ok = sum(1 for r in rows if r[5] == "ok")
    md = ["| clause | spec | model | vectors | sv tests | status |", "|---|---|---|---|---|---|"]
    for k, text, m, v, t, st in rows:
        short = text if len(text) < 90 else text[:87] + "..."
        md.append(f"| `{k}` | {short} | {m or '-'} | {v or '-'} | {t or '-'} | {st} |")
    summary = (f"{len(rows)} clauses: {n_ok} checked, "
               f"{sum(1 for r in rows if r[5].startswith('waived'))} waived, {len(errs)} problems")
    if a.out:
        with open(a.out, "w") as f:
            f.write("# Spec traceability\n\n" + summary + "\n\n" + "\n".join(md) + "\n")
    for e in errs:
        print("SPEC " + e)
    print(f"SPEC {'PASSED' if not errs else 'FAILED'} ({summary})")
    return 1 if errs else 0


if __name__ == "__main__":
    sys.exit(main())
