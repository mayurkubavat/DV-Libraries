"""Unit tests for tools/std_perf_diff.py, std_perf_html.py, and std_perf_trend.py.

Run with:
    python3 -m unittest discover -s tests/py -v
"""

import contextlib
import html.parser
import io
import json
import os
import sqlite3
import sys
import tempfile
import unittest

TOOLS_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "tools"))
BUILD_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "build"))
if TOOLS_DIR not in sys.path:
    sys.path.insert(0, TOOLS_DIR)

import std_perf_diff as D  # noqa: E402
import std_perf_html as H  # noqa: E402
import std_perf_trend as T  # noqa: E402


def make_hist(name, values, kind="hist", unmatched=0, aborted=0, out_max=4, reorders=0):
    """Build a synthetic hist/span metric dictionary matching std_perf.c output."""
    by_val = {}
    for v in values:
        by_val[v] = by_val.get(v, 0) + 1
    n = len(values)
    buckets = [[v, v, c] for v, c in sorted(by_val.items())]
    m = {
        "name": name,
        "kind": kind,
        "count": n,
        "mean": (sum(values) / n) if n else 0.0,
        "min": min(values) if n else 0,
        "max": max(values) if n else 0,
        "buckets": buckets,
    }
    for p_val, key in ((50, "p50"), (90, "p90"), (99, "p99"), (99.9, "p999")):
        m[key] = D.pct(buckets, n, p_val, m["min"], m["max"])
    if kind == "span":
        m.update({
            "begins": n + unmatched + aborted,
            "outstanding": unmatched,
            "outstanding_max": out_max,
            "unmatched": unmatched,
            "aborted": aborted,
            "reorders": reorders,
        })
    return m


def make_rate(name, total, windows, window=100, capacity=None, series=None):
    """Build a synthetic rate metric dictionary."""
    per_win = total / windows if windows else 0.0
    m = {
        "name": name,
        "kind": "rate",
        "window": window,
        "windows": windows,
        "total": total,
        "mean": per_win,
        "per_tick": per_win / window if window else 0.0,
        "peak": max(series) if series else per_win,
        "min": min(series) if series else 0.0,
    }
    if capacity is not None:
        m["capacity"] = capacity
        m["efficiency"] = m["per_tick"] / capacity
    if series is not None:
        m["series"] = list(series)
    return m


def make_gauge(name, mean_val, max_val, samples=100):
    """Build a synthetic gauge metric dictionary."""
    iv = max(1, int(round(mean_val)))
    return {
        "name": name,
        "kind": "gauge",
        "count": samples,
        "mean": float(mean_val),
        "min": 0,
        "max": int(max_val),
        "p50": float(iv),
        "p90": float(min(max_val, iv + 1)),
        "p99": float(min(max_val, iv + 2)),
        "p999": float(max_val),
        "buckets": [[iv, iv, samples]],
    }


def make_report(metrics_list, regions=None, schema="std_perf/1"):
    """Wrap metrics and regions in a report dictionary."""
    return {"schema": schema, "metrics": metrics_list, "regions": regions or []}


class _HTMLStructureCheck(html.parser.HTMLParser):
    def __init__(self):
        super().__init__()
        self.svg_count = 0
        self.external_urls = []

    def handle_starttag(self, tag, attrs):
        if tag == "svg":
            self.svg_count += 1
        for k, v in attrs:
            if v and ("http://" in v or "https://" in v):
                self.external_urls.append((tag, k, v))


class ToolTestBase(unittest.TestCase):
    """Shared temporary file helpers for tool unit tests."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()

    def tearDown(self):
        self.tmp.cleanup()

    def write_json(self, filename, obj):
        path = os.path.join(self.tmp.name, filename)
        with open(path, "w", encoding="utf-8") as f:
            json.dump(obj, f)
        return path

    def run_quiet(self, fn, *args, **kwargs):
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = fn(*args, **kwargs)
        return rc, buf.getvalue()


class TestStdPerfDiff(ToolTestBase):
    """Tests for std_perf_diff.py exact integer ceiling percentiles, check, merge, diff, and csv."""

    def test_exact_integer_ceiling_percentile_no_float_drift(self):
        vals_1000 = list(range(1, 1001))
        m1000 = make_hist("lat", vals_1000)
        self.assertEqual(m1000["p50"], 500.0)
        self.assertEqual(m1000["p90"], 900.0)
        self.assertEqual(m1000["p99"], 990.0)
        self.assertEqual(m1000["p999"], 999.0)

        # In IEEE-754 float, math.ceil((7.0 / 100.0) * 100) == 8 and (14.0 / 100.0) * 100 -> 15!
        # Exact integer ceiling must return 7 and 14 respectively.
        vals_100 = list(range(1, 101))
        buckets_100 = [[v, v, 1] for v in vals_100]
        self.assertEqual(D.pct(buckets_100, 100, 7.0, 1, 100), 7.0)
        self.assertEqual(D.pct(buckets_100, 100, 14.0, 1, 100), 14.0)
        # Also verify p99.9 on n=500 -> ceil(499.5) = 500, and n=2000 -> 1998.
        buckets_2000 = [[v, v, 1] for v in range(1, 2001)]
        self.assertEqual(D.pct(buckets_2000, 2000, 99.9, 1, 2000), 1998.0)

    def test_check_accepts_std_perf_and_legacy_dv_perf_schemas(self):
        r_std = make_report(
            [
                make_hist("axi.lat", [10, 20, 30], kind="span", aborted=2),
                make_hist("axi.lat{op=rd}", [10, 20], kind="span"),
            ],
            regions=[{"name": "roi", "t0": 100, "t1": 500, "metrics": []}],
            schema="std_perf/1",
        )
        r_leg = make_report([make_hist("legacy.lat", [5, 6])], schema="dv_perf/1")
        tr = [{"ph": "b", "name": "axi", "id": 1, "ts": 10}, {"ph": "e", "name": "axi", "id": 1, "ts": 25}]
        rc, out = self.run_quiet(
            D.cmd_check,
            [
                self.write_json("std.json", r_std),
                self.write_json("leg.json", r_leg),
                self.write_json("tr.json", tr),
            ],
        )
        self.assertEqual(rc, 0)
        self.assertIn("std_perf/1", out)
        self.assertIn("dv_perf/1", out)
        self.assertIn("1 begins / 1 ends", out)

    def test_merge_recomputes_percentiles_and_sums_aborted(self):
        r1 = make_report([make_hist("s", list(range(1, 501)), kind="span", aborted=3)])
        r2 = make_report([make_hist("s", list(range(501, 1001)), kind="span", aborted=4)])
        out_path = os.path.join(self.tmp.name, "merged.json")
        rc, _ = self.run_quiet(
            D.cmd_merge, out_path, [self.write_json("1.json", r1), self.write_json("2.json", r2)]
        )
        self.assertEqual(rc, 0)
        merged = D.load(out_path)
        self.assertEqual(merged["schema"], "std_perf/1")
        ms = D.metrics(merged)["s"]
        self.assertEqual(ms["count"], 1000)
        self.assertEqual(ms["aborted"], 7)
        self.assertEqual(ms["p999"], 999.0)

    def test_diff_and_csv(self):
        base = make_report([make_hist("lat", [10] * 50), make_rate("bw", 1000, 10, capacity=2.0)])
        cand = make_report([make_hist("lat", [25] * 50), make_rate("bw", 600, 10, capacity=2.0)])
        rc, out = self.run_quiet(
            D.cmd_diff, self.write_json("b.json", base), self.write_json("n.json", cand), 5.0, 0.0
        )
        self.assertEqual(rc, 1)
        self.assertIn("REGRESSION", out)

        rc_csv, csv_out = self.run_quiet(D.cmd_csv, self.write_json("b.json", base))
        self.assertEqual(rc_csv, 0)
        self.assertIn("lat,hist,p99,10.0", csv_out)


class TestStdPerfHtml(ToolTestBase):
    """Tests for std_perf_html.py standalone zero-CDN HTML5 dashboard generator."""

    def test_full_dashboard_zero_cdn_littles_law_and_baseline_pills(self):
        # Prefix 'fifo': L=2.0, lambda=0.10/tick, W=20.0 -> L/(lambda*W) = 1.000 (OK)
        # Prefix 'badq': L=5.0, lambda=0.10/tick, W=20.0 -> L/(lambda*W) = 2.500 (WARN outside 0.95..1.05)
        base = make_report([
            make_hist("fifo.sojourn", [20] * 100, kind="span"),
            make_hist("fifo.sojourn{vc=0}", [20] * 60, kind="span"),
            make_gauge("fifo.occ", 2.0, 8),
            make_rate("fifo.out", 100, 10, window=100, capacity=0.25, series=[10] * 10),
            make_hist("badq.sojourn", [20] * 100, kind="span"),
            make_gauge("badq.occ", 5.0, 12),
            make_rate("badq.out", 100, 10, window=100),
            make_hist("fast.lat", [40] * 50, kind="hist"),
            {"name": "link.util", "kind": "bins", "total": 1000, "bins": {"active": 700, "bp_stall": 200, "idle": 100}},
            {"name": "drops", "kind": "counter", "value": 0},
            {"name": "l1.hit", "kind": "ratio", "value": 0.95, "num": 95, "den": 100},
        ])
        cand = make_report(
            [
                make_hist("fifo.sojourn", [30] * 100, kind="span", aborted=2),  # regressed vs 20
                make_hist("fifo.sojourn{vc=0}", [30] * 60, kind="span"),
                make_gauge("fifo.occ", 3.0, 9),
                make_rate("fifo.out", 100, 10, window=100, capacity=0.25, series=[8, 12, 10, 9, 11, 10, 10, 9, 11, 10]),
                make_hist("badq.sojourn", [20] * 100, kind="span"),
                make_gauge("badq.occ", 5.0, 12),
                make_rate("badq.out", 100, 10, window=100),
                make_hist("fast.lat", [20] * 50, kind="hist"),  # improved vs 40
                {"name": "link.util", "kind": "bins", "total": 1000, "bins": {"active": 650, "bp_stall": 250, "idle": 100}},
                {"name": "drops", "kind": "counter", "value": 2},
                {"name": "l1.hit", "kind": "ratio", "value": 0.96, "num": 96, "den": 100},
            ],
            regions=[
                {
                    "name": "steady",
                    "t0": 100,
                    "t1": 1100,
                    "metrics": [{"name": "fifo.sojourn", "kind": "span", "count": 100, "mean": 30.0, "p50": 30, "p99": 30, "max": 30}],
                }
            ],
        )
        trace = [
            {"ph": "b", "cat": "span", "name": "fifo.sojourn", "id": 1, "ts": 10.0},
            {"ph": "e", "cat": "span", "name": "fifo.sojourn", "id": 1, "ts": 40.0},
            {"ph": "C", "name": "fifo.occ", "ts": 20.0, "args": {"value": 3}},
        ]

        base_p = self.write_json("base.json", base)
        cand_p = self.write_json("cand.json", cand)
        trace_p = self.write_json("trace.json", trace)
        out_html = os.path.join(self.tmp.name, "dash.html")

        rc, _ = self.run_quiet(
            H.main,
            [cand_p, "-o", out_html, "--baseline", base_p, "--trace", trace_p, "--title", "Unit Test Dashboard"],
        )
        self.assertEqual(rc, 0)
        with open(out_html, "r", encoding="utf-8") as f:
            doc = f.read()

        self.assertIn("<!DOCTYPE html>", doc)
        self.assertIn("Unit Test Dashboard", doc)
        self.assertNotIn("http://", doc)
        self.assertNotIn("https://", doc)

        parser = _HTMLStructureCheck()
        parser.feed(doc)
        self.assertEqual(parser.external_urls, [])
        self.assertGreaterEqual(parser.svg_count, 8)

        # Verify Little's Law badges (fifo = 1.000 PASS, badq = 2.500 WARN)
        self.assertIn("[PASS]", doc)
        self.assertIn("[WARN]", doc)
        # Verify baseline regression & improvement pills
        self.assertIn("pill-bad", doc)
        self.assertIn("pill-good", doc)
        # Verify Regions & Trace sections rendered
        self.assertIn("steady", doc)
        self.assertIn("Trace Event Summary", doc)


class TestStdPerfTrend(ToolTestBase):
    """Tests for std_perf_trend.py SQLite ingest, multi-commit HTML trend dashboard, and PR Markdown."""

    def test_five_commit_ingest_idempotency_trend_html_and_pr_markdown(self):
        db_path = os.path.join(self.tmp.name, "perf_history.sqlite")
        # 5 simulated commits: commits 1..3 steady, commit 4 regresses latency/bw/stall, commit 5 partially recovers
        sim_commits = [
            ("a100001", "2026-11-01T10:00:00Z", 20, 800, 100),
            ("b200002", "2026-11-02T10:00:00Z", 21, 790, 110),
            ("c300003", "2026-11-03T10:00:00Z", 20, 810, 95),
            ("d400004", "2026-11-04T10:00:00Z", 36, 520, 320),  # step regression on lat, bw, stall %
            ("e500005", "2026-11-05T10:00:00Z", 16, 860, 80),   # improved vs commit 3 & 4
        ]
        json_paths = []
        for idx, (sha, ts, lat_v, bw_tot, stall_cyc) in enumerate(sim_commits):
            rep = make_report([
                make_hist("noc.rd_lat", [lat_v - 2, lat_v, lat_v + 4] * 40, kind="span"),
                make_rate("noc.rd_bw", bw_tot, 10, window=100, capacity=1.0),
                {
                    "name": "noc.util",
                    "kind": "bins",
                    "total": 1000,
                    "bins": {"active": 1000 - stall_cyc - 100, "bp_stall": stall_cyc, "idle": 100},
                },
            ])
            p = self.write_json(f"c_{idx}.json", rep)
            json_paths.append(p)
            rc, _ = self.run_quiet(
                T.main,
                ["ingest", "--db", db_path, "--commit", sha, "--branch", "main", "--tag", "axi64", "--ts", ts, p],
            )
            self.assertEqual(rc, 0)

        # Verify idempotency: re-ingesting commit 0 does not add duplicate rows
        with contextlib.closing(sqlite3.connect(db_path)) as conn:
            before_runs = conn.execute("SELECT COUNT(*) FROM runs").fetchone()[0]
            before_stats = conn.execute("SELECT COUNT(*) FROM metric_stats").fetchone()[0]
        self.run_quiet(
            T.main,
            [
                "ingest",
                "--db",
                db_path,
                "--commit",
                sim_commits[0][0],
                "--branch",
                "main",
                "--tag",
                "axi64",
                "--ts",
                sim_commits[0][1],
                json_paths[0],
            ],
        )
        with contextlib.closing(sqlite3.connect(db_path)) as conn:
            after_runs = conn.execute("SELECT COUNT(*) FROM runs").fetchone()[0]
            after_stats = conn.execute("SELECT COUNT(*) FROM metric_stats").fetchone()[0]
        self.assertEqual(before_runs, 5)
        self.assertEqual(after_runs, 5)
        self.assertEqual(before_stats, after_stats)

        # Generate trend HTML (and also save build/sample_trends.html artifact)
        trend_html = os.path.join(self.tmp.name, "perf_trends.html")
        rc_h, _ = self.run_quiet(
            T.main, ["html", "--db", db_path, "-o", trend_html, "--branch", "main", "--limit", "30"]
        )
        self.assertEqual(rc_h, 0)
        with open(trend_html, "r", encoding="utf-8") as f:
            tdoc = f.read()

        self.assertIn("<!DOCTYPE html>", tdoc)
        self.assertIn("STEP REGRESSION", tdoc)
        self.assertIn("d400004", tdoc)
        self.assertNotIn("http://", tdoc)
        self.assertNotIn("https://", tdoc)

        parser = _HTMLStructureCheck()
        parser.feed(tdoc)
        self.assertEqual(parser.external_urls, [])
        self.assertGreaterEqual(parser.svg_count, 4)

        os.makedirs(BUILD_DIR, exist_ok=True)
        sample_trends = os.path.join(BUILD_DIR, "sample_trends.html")
        with open(sample_trends, "w", encoding="utf-8") as f:
            f.write(tdoc)

        # PR Markdown: commit 3 -> commit 4 must flag REGRESSION (rc == 1)
        md_reg_path = os.path.join(self.tmp.name, "pr_reg.md")
        rc_md_bad, _ = self.run_quiet(
            T.main, ["markdown", json_paths[2], json_paths[3], "--threshold", "5.0", "-o", md_reg_path]
        )
        self.assertEqual(rc_md_bad, 1)
        with open(md_reg_path, "r", encoding="utf-8") as f:
            md_bad = f.read()
        self.assertIn("REGRESSION", md_bad)
        self.assertIn("| Status | Metric |", md_bad)

        # PR Markdown: commit 2 -> commit 4 vs commit 2 -> commit 5 (IMPROVED / PASS, rc == 0)
        md_ok_path = os.path.join(self.tmp.name, "pr_ok.md")
        rc_md_ok, _ = self.run_quiet(
            T.main, ["markdown", json_paths[2], json_paths[4], "--threshold", "5.0", "-o", md_ok_path]
        )
        self.assertEqual(rc_md_ok, 0)
        with open(md_ok_path, "r", encoding="utf-8") as f:
            md_ok = f.read()
        self.assertIn("IMPROVED", md_ok)
        self.assertIn("PASS", md_ok)


if __name__ == "__main__":
    unittest.main()
