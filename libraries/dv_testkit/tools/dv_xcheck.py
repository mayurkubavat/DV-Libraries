#!/usr/bin/env python3
"""dv_xcheck.py - compare an implementation's vector results with the model's.

    dv_xcheck.py <impl.txt> <model.txt> [--rules spec/tolerance.rules] [--name N]

Both files come from running the same .vec file: one through the SV runner
(dv_vec_pkg), one through the reference model (dv_vec.h). Each line is

    <vec line> <kind> <object> <stat> <value>      or      <vec line> - <object> <stat> missing

Every (line, object, stat) present in either file must be present in both
and agree under the first matching tolerance rule:

    # kind  stat-glob  rule  arg
    hist    p*         hdr   7      exact when model < 2^arg, else |d| <= model * 2^(1-arg)
    *       std        rel   1e-6   |d| <= arg * max(1, |model|)
    *       *          abs   0      |d| <= arg

The model is the reference: tolerances are relative to its value.

CONTRACT
  * [xcheck.keys] A value is keyed by (vec line, object, stat); lines that
    do not have 5 fields are ignored. A key in one file only is a mismatch.
  * [xcheck.missing] "missing" in both files agrees; "missing" in one file
    and a number in the other is a mismatch.
  * [xcheck.rules] Of the rules file's rules, in order, then the built-in
    "* * rel 1e-9", the first whose kind glob matches the model's kind and
    whose stat glob matches the stat applies. With d = |impl - model|:
    abs passes when d <= arg; rel when d <= arg * max(1, |model|); hdr is
    exact when |model| < 2^arg, else passes when d <= |model| * 2^(1-arg).
    A rules line that is not "<kind> <stat> hdr|rel|abs <arg>" stops the
    tool with an error.
  * [xcheck.exit] Prints a "MISMATCH line <n>: ..." line per mismatch (the
    first --max-report of them), then "XCHECK <name> PASSED|FAILED (<n>
    values, <m> mismatches)"; exit 1 on any mismatch, else 0.
"""
import argparse
import fnmatch
import sys

DEFAULT_RULES = [("*", "*", "rel", 1e-9)]


def load_rules(path):
    """Rules from a tolerance.rules file, then the default rule [xcheck.rules]."""
    rules = []
    if not path:
        return DEFAULT_RULES
    with open(path) as f:
        for no, ln in enumerate(f, 1):
            ln = ln.split("#", 1)[0].split()
            if not ln:
                continue
            if len(ln) != 4 or ln[2] not in ("hdr", "rel", "abs"):
                sys.exit(f"{path}:{no}: want '<kind> <stat-glob> hdr|rel|abs <arg>'")
            rules.append((ln[0], ln[1], ln[2], float(ln[3])))
    return rules + DEFAULT_RULES


def load(path):
    """{(line, object, stat): (kind, value or None for missing)} of a results file [xcheck.keys]."""
    out = {}
    with open(path) as f:
        for ln in f:
            p = ln.split()
            if len(p) != 5:
                continue
            key = (int(p[0]), p[2], p[3])
            out[key] = (p[1], None if p[4] == "missing" else float(p[4]))
    return out


def rule_for(rules, kind, stat):
    """(rule, arg) of the first rule matching kind and stat [xcheck.rules]."""
    for k, s, r, a in rules:
        if fnmatch.fnmatchcase(kind, k) and fnmatch.fnmatchcase(stat, s):
            return r, a
    return "rel", 1e-9


def agree(rule, arg, impl, model):
    """(passes, tolerance used) for one value pair under rule/arg [xcheck.rules]."""
    d = abs(impl - model)
    if rule == "abs":
        return d <= arg, arg
    if rule == "rel":
        tol = arg * max(1.0, abs(model))
        return d <= tol, tol
    bits = int(arg)  # hdr
    if abs(model) < 2 ** bits:
        return d == 0, 0.0
    tol = abs(model) * 2.0 ** (1 - bits)
    return d <= tol, tol


def main(argv=None):
    """Command line entry point; returns the exit status [xcheck.exit]."""
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("impl")
    ap.add_argument("model")
    ap.add_argument("--rules")
    ap.add_argument("--name", default="")
    ap.add_argument("--max-report", type=int, default=20)
    a = ap.parse_args(argv)
    rules = load_rules(a.rules)
    imp, mod = load(a.impl), load(a.model)
    bad = []
    for key in sorted(set(imp) | set(mod)):
        line, obj, stat = key
        if key not in imp or key not in mod:
            side = "implementation" if key not in imp else "model"
            bad.append(f"line {line}: {obj} {stat}: no value from the {side}")
            continue
        (ki, vi), (km, vm) = imp[key], mod[key]
        if vi is None or vm is None:
            if (vi is None) != (vm is None):
                bad.append(f"line {line}: {obj} {stat}: implementation {'missing' if vi is None else vi:}, "
                           f"model {'missing' if vm is None else vm}")
            continue
        r, arg = rule_for(rules, km, stat)
        ok, tol = agree(r, arg, vi, vm)
        if not ok:
            bad.append(f"line {line}: {obj} {stat}: implementation {vi:.10g}, model {vm:.10g} "
                       f"(|d| {abs(vi - vm):.3g} > {r} tol {tol:.3g})")
    name = a.name or a.impl
    n = len(set(imp) | set(mod))
    for b in bad[: a.max_report]:
        print("MISMATCH " + b)
    if len(bad) > a.max_report:
        print(f"... {len(bad) - a.max_report} more")
    print(f"XCHECK {name} {'PASSED' if not bad else 'FAILED'} ({n} values, {len(bad)} mismatches)")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
