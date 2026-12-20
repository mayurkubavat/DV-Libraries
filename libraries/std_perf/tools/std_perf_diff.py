#!/usr/bin/env python3
"""Offline validation, regression diff, multi-seed merge, and CSV export for std_perf reports.

Subcommands:
  check  FILE...                  Validate JSON reports (std_perf/1 or dv_perf/1) and Chrome traces
  diff   BASE NEW [--threshold 5] Gate performance regressions (exits 1 on gating regression)
  merge  OUT FILE...              Merge reports across seeds with exact bucket-level percentile recompute
  csv    FILE                     Flatten report metrics and regions into name,kind,stat,value CSV rows
"""

import argparse
import json
import math
import sys

VALID_SCHEMAS = ("std_perf/1", "dv_perf/1")

GATE = {
    "hist": [("mean", 1), ("p90", 1), ("p99", 1)],
    "span": [("mean", 1), ("p90", 1), ("p99", 1)],
    "rate": [("per_tick", -1)],
}

INFO = {
    "hist": [("p50", 1), ("p999", 1), ("max", 1)],
    "span": [("p50", 1), ("p999", 1), ("max", 1), ("outstanding_max", 0), ("aborted", 0)],
    "gauge": [("mean", 0), ("p99", 0), ("max", 0)],
    "rate": [("peak", -1), ("min", -1), ("efficiency", -1)],
    "counter": [("value", 0)],
    "ratio": [("value", 0)],
}

ADDITIVE = ("count", "total", "value", "begins", "unmatched", "aborted", "reorders")


def load(path):
    """Load and parse a JSON performance report or Chrome trace file from path."""
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def metrics(rep):
    """Return a name-indexed dictionary of metric entries from parsed report rep."""
    return {m["name"]: m for m in rep.get("metrics", [])}


def base_name(name):
    """Extract parent metric name from 'base{k=v}', or return None if unlabelled."""
    i = name.find("{")
    return name[:i] if i > 0 and name.endswith("}") else None


def check_children(ms):
    """Verify every labelled child metric has a parent and child sums never exceed parent."""
    sums = {}
    for name, m in ms.items():
        b = base_name(name)
        if b is None:
            continue
        for k in ("count", "total", "value"):
            if isinstance(m.get(k), (int, float)) and m["kind"] != "ratio":
                sums[(b, k)] = sums.get((b, k), 0) + m[k]
    for (b, k), v in sums.items():
        assert b in ms, f"labelled children of '{b}' without the base metric"
        have = ms[b].get(k, 0)
        assert v <= have + 1e-6 * max(1.0, abs(have)), f"{b}: children {k} {v} > base {have}"
    return sum(1 for n in ms if base_name(n))


def cmd_check(files):
    """Validate report schema, histogram bucket sums, label rollups, regions, or trace events."""
    for path in files:
        data = load(path)
        if isinstance(data, list):
            phases = {e.get("ph") for e in data}
            opens = sum(e.get("ph") == "b" for e in data)
            closes = sum(e.get("ph") == "e" for e in data)
            print(f"{path}: trace, {len(data)} events, phases {sorted(phases)}, {opens} begins / {closes} ends")
        else:
            schema = data.get("schema")
            assert schema in VALID_SCHEMAS, f"{path}: unknown schema {schema!r}"
            ms = metrics(data)
            for m in data["metrics"]:
                if "buckets" in m:
                    n = sum(b[2] for b in m["buckets"])
                    assert n == m["count"], f"{m['name']}: bucket sum {n} != count {m['count']}"
            kids = check_children(ms)
            regs = data.get("regions", [])
            for r in regs:
                assert {"name", "t0", "t1", "metrics"} <= set(r), f"{path}: malformed region {r.get('name')}"
                assert r["t1"] >= r["t0"], f"{path}: region {r['name']} ends before it starts"
            print(
                f"{path}: report ({schema}), {len(data['metrics'])} metrics ({kids} labelled), "
                f"{len(regs)} regions, bucket sums and label rollups consistent"
            )
    return 0


def pct(buckets, count, p, lo, hi):
    """Compute exact nearest-rank percentile p (0..100) from [lo, hi, n] histogram buckets."""
    if not count:
        return 0.0
    n = int(count)
    target = (int(round(p * 1000)) * n + 99999) // 100000
    target = max(1, min(n, target))
    acc = 0
    for b_lo, b_hi, cnt in buckets:
        acc += cnt
        if acc >= target:
            v = b_lo if b_lo == b_hi else (b_lo + b_hi) // 2
            return float(min(max(v, lo), hi))
    return float(hi)


def merge_metric(d, m, buckets_ok=True):
    """Merge metric dictionary m into accumulator dictionary d in place."""
    kind = m["kind"]
    if buckets_ok and "buckets" in m and "buckets" in d:
        bk = {(b[0], b[1]): b[2] for b in d["buckets"]}
        for b_lo, b_hi, n in m["buckets"]:
            bk[(b_lo, b_hi)] = bk.get((b_lo, b_hi), 0) + n
        d["buckets"] = sorted([b_lo, b_hi, n] for (b_lo, b_hi), n in bk.items())
    if kind in ("hist", "span", "gauge"):
        tot = d["count"] + m["count"]
        if tot:
            d["mean"] = (d["mean"] * d["count"] + m["mean"] * m["count"]) / tot
        if "min" in d and "min" in m:
            d["min"] = min(d["min"], m["min"]) if d["count"] else m["min"]
        if "max" in d and "max" in m:
            d["max"] = max(d["max"], m["max"])
        d["count"] = tot
        for k in ADDITIVE[3:]:
            if k in m and k in d:
                d[k] += m[k]
        if "buckets" in d:
            for p_val, key in ((50, "p50"), (90, "p90"), (99, "p99"), (99.9, "p999")):
                d[key] = pct(d["buckets"], tot, p_val, d.get("min", 0), d.get("max", 0))
        else:
            for key in ("p50", "p90", "p99", "p999"):
                d.pop(key, None)
        d.pop("std", None)
    elif kind == "rate":
        d["total"] += m["total"]
        if "windows" in d:
            d["windows"] += m["windows"]
            d["peak"] = max(d["peak"], m["peak"])
            d["min"] = min(d["min"], m["min"])
            d["mean"] = d["total"] / d["windows"] if d["windows"] else 0.0
            d["per_tick"] = d["mean"] / d["window"] if d["window"] else 0.0
            if d.get("capacity"):
                d["efficiency"] = d["per_tick"] / d["capacity"]
                d["peak_efficiency"] = d["peak"] / (d["window"] * d["capacity"]) if d["window"] else 0.0
        else:
            d.pop("per_tick", None)
        d.pop("series", None)
    elif kind == "bins":
        bins = d["bins"] if "bins" in d else d
        src = m["bins"] if "bins" in m else m
        for k, v in src.items():
            if k not in ("name", "kind", "total") and isinstance(v, (int, float)):
                bins[k] = bins.get(k, 0) + v
        if "total" in d:
            d["total"] += m.get("total", 0)
    elif kind == "counter":
        d["value"] += m["value"]
    elif kind == "ratio":
        if "num" in d and "num" in m:
            d["num"] += m["num"]
            d["den"] += m["den"]
            d["value"] = d["num"] / d["den"] if d["den"] else 0.0
        else:
            d.pop("value", None)


def cmd_merge(out, files):
    """Merge multiple JSON reports from files and write combined std_perf/1 report to out."""
    merged, order = {}, []
    regions, rorder = {}, []
    for path in files:
        rep = load(path)
        assert rep.get("schema") in VALID_SCHEMAS, f"{path}: unknown schema {rep.get('schema')!r}"
        for name, m in metrics(rep).items():
            if name not in merged:
                merged[name] = json.loads(json.dumps(m))
                merged[name]["runs"] = 1
                order.append(name)
                continue
            merged[name]["runs"] += 1
            merge_metric(merged[name], m)
        for r in rep.get("regions", []):
            if r["name"] not in regions:
                regions[r["name"]] = {
                    "name": r["name"],
                    "runs": 1,
                    "ticks": r["t1"] - r["t0"],
                    "metrics": {x["name"]: json.loads(json.dumps(x)) for x in r["metrics"]},
                    "order": [x["name"] for x in r["metrics"]],
                }
                rorder.append(r["name"])
                continue
            g = regions[r["name"]]
            g["runs"] += 1
            g["ticks"] += r["t1"] - r["t0"]
            for x in r["metrics"]:
                if x["name"] in g["metrics"]:
                    merge_metric(g["metrics"][x["name"]], x, buckets_ok=False)
                else:
                    g["metrics"][x["name"]] = json.loads(json.dumps(x))
                    g["order"].append(x["name"])
    regs = []
    for n in rorder:
        g = regions[n]
        if g["runs"] > 1:
            for x in g["metrics"].values():
                for key in ("p50", "p90", "p99", "p999", "max"):
                    x.pop(key, None)
        regs.append({
            "name": n,
            "runs": g["runs"],
            "t0": 0,
            "t1": g["ticks"],
            "metrics": [g["metrics"][k] for k in g["order"]],
        })
    with open(out, "w", encoding="utf-8") as f:
        json.dump(
            {
                "schema": "std_perf/1",
                "merged_from": files,
                "metrics": [merged[n] for n in order],
                "regions": regs,
            },
            f,
            indent=1,
        )
    print(f"merged {len(files)} reports, {len(order)} metrics, {len(regs)} regions -> {out}")
    return 0


def diff_metrics(b, n, threshold, min_abs, prefix=""):
    """Compare baseline map b and candidate map n, returning (rows, regression_count)."""
    regress = 0
    rows = []
    for name in sorted(set(b) & set(n)):
        mb, mn = b[name], n[name]
        kind = mn["kind"]
        label = prefix + name
        if kind == "bins":
            bb = mb.get("bins", {k: v for k, v in mb.items() if k not in ("name", "kind", "total")})
            bn = mn.get("bins", {k: v for k, v in mn.items() if k not in ("name", "kind", "total")})
            tb, tn = sum(bb.values()) or 1, sum(bn.values()) or 1
            for k in bn:
                fb, fn = bb.get(k, 0) / tb, bn[k] / tn
                if abs(fn - fb) * 100.0 > threshold:
                    rows.append((label, f"frac.{k}", fb, fn, (fn - fb) * 100.0, "shift (points)"))
            continue
        for stats, gate in ((GATE.get(kind, []), True), (INFO.get(kind, []), False)):
            for s, sign in stats:
                if s not in mb or s not in mn:
                    continue
                vb, vn = float(mb[s]), float(mn[s])
                if abs(vn - vb) <= (min_abs if kind not in ("ratio",) and s != "efficiency" else 0.0):
                    continue
                change = (vn - vb) / abs(vb) * 100.0 if vb else math.inf
                if abs(change) <= threshold:
                    continue
                worse = sign * change > 0
                if gate and worse:
                    tag = "REGRESSION"
                    regress += 1
                elif gate:
                    tag = "improved"
                else:
                    tag = "info"
                rows.append((label, s, vb, vn, change, tag))
    for name in sorted(set(b) - set(n)):
        rows.append((prefix + name, "-", 0.0, 0.0, 0.0, "missing in new"))
    return rows, regress


def compare_reports(rb, rn, threshold=5.0, min_abs=1.0):
    """Compare two loaded report dicts rb and rn across top-level metrics and shared regions."""
    assert rb.get("schema") in VALID_SCHEMAS, f"baseline has unknown schema {rb.get('schema')!r}"
    assert rn.get("schema") in VALID_SCHEMAS, f"candidate has unknown schema {rn.get('schema')!r}"
    rows, regress = diff_metrics(metrics(rb), metrics(rn), threshold, min_abs)
    gb = {r["name"]: r for r in rb.get("regions", [])}
    gn = {r["name"]: r for r in rn.get("regions", [])}
    for name in sorted(set(gb) & set(gn)):
        r2, n2 = diff_metrics(
            {m["name"]: m for m in gb[name]["metrics"]},
            {m["name"]: m for m in gn[name]["metrics"]},
            threshold,
            min_abs,
            prefix=name + "/",
        )
        rows += r2
        regress += n2
    for name in sorted(set(gb) - set(gn)):
        rows.append((name + "/", "-", 0.0, 0.0, 0.0, "region missing in new"))
    return rows, regress


def cmd_diff(base, new, threshold, min_abs):
    """Print metric/region differences between base and new; return 1 on gating regression."""
    rb, rn = load(base), load(new)
    rows, regress = compare_reports(rb, rn, threshold, min_abs)
    w = max([len(r[0]) for r in rows] + [10])
    for r in rows:
        print(f"{r[0]:<{w}} {r[1]:<16} {r[2]:>10.4g} -> {r[3]:<10.4g} {r[4]:+8.1f}%  {r[5]}")
    print(f"{regress} regression(s) beyond {threshold}% and {min_abs} abs ({len(rows)} changes listed)")
    return 1 if regress else 0


def cmd_csv(path):
    """Print flattened name,kind,stat,value CSV rows for report at path."""
    rep = load(path)
    assert rep.get("schema") in VALID_SCHEMAS, f"{path}: unknown schema {rep.get('schema')!r}"
    print("name,kind,stat,value")
    for m in rep["metrics"]:
        for k, v in m.items():
            if isinstance(v, (int, float)) and k != "name":
                print(f"{m['name']},{m['kind']},{k},{v}")
        for k, v in m.get("bins", {}).items():
            print(f"{m['name']},{m['kind']},bin.{k},{v}")
    for r in rep.get("regions", []):
        for m in r["metrics"]:
            for k, v in m.items():
                if isinstance(v, (int, float)):
                    print(f"{r['name']}/{m['name']},{m['kind']},{k},{v}")
    return 0


def main(argv=None):
    """Parse CLI arguments and dispatch to check, diff, merge, or csv."""
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--check", nargs="+", metavar="FILE", help=argparse.SUPPRESS)
    sub = ap.add_subparsers(dest="cmd")

    p_chk = sub.add_parser("check")
    p_chk.add_argument("files", nargs="+")

    p_dif = sub.add_parser("diff")
    p_dif.add_argument("base")
    p_dif.add_argument("new")
    p_dif.add_argument("--threshold", type=float, default=5.0, help="percent change threshold (default 5.0)")
    p_dif.add_argument("--min-abs", type=float, default=1.0, help="minimum absolute change (default 1.0)")

    p_mrg = sub.add_parser("merge")
    p_mrg.add_argument("out")
    p_mrg.add_argument("files", nargs="+")

    p_csv = sub.add_parser("csv")
    p_csv.add_argument("file")

    a = ap.parse_args(argv)
    if a.check:
        return cmd_check(a.check)
    if a.cmd == "check":
        return cmd_check(a.files)
    if a.cmd == "diff":
        return cmd_diff(a.base, a.new, a.threshold, a.min_abs)
    if a.cmd == "merge":
        return cmd_merge(a.out, a.files)
    if a.cmd == "csv":
        return cmd_csv(a.file)
    ap.print_help()
    return 2


if __name__ == "__main__":
    sys.exit(main())
