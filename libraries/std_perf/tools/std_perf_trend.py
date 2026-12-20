#!/usr/bin/env python3
"""SQLite regression history store, multi-commit SVG trend HTML generator, and PR Markdown reporter.

Subcommands:
  ingest    --db DB --commit SHA --branch BR [--tag CFG] [--ts ISO] REPORT.json
  html      --db DB -o perf_trends.html [--branch main] [--limit 30]
  markdown  BASE.json NEW.json [--threshold 5.0] [-o pr_perf.md]
"""

import argparse
import contextlib
from datetime import datetime, timezone
import html
import math
import os
import sqlite3
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import std_perf_diff as perf_diff  # noqa: E402

VALID_SCHEMAS = ("std_perf/1", "dv_perf/1")

SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS runs (
    seq        INTEGER PRIMARY KEY AUTOINCREMENT,
    commit_sha TEXT NOT NULL,
    tag        TEXT NOT NULL,
    branch     TEXT NOT NULL,
    ts         TEXT NOT NULL,
    schema_ver TEXT NOT NULL,
    UNIQUE(commit_sha, tag)
);

CREATE TABLE IF NOT EXISTS metric_stats (
    commit_sha TEXT NOT NULL,
    tag        TEXT NOT NULL,
    metric     TEXT NOT NULL,
    kind       TEXT NOT NULL,
    stat       TEXT NOT NULL,
    value      REAL NOT NULL,
    PRIMARY KEY(commit_sha, tag, metric, stat)
);

CREATE INDEX IF NOT EXISTS idx_runs_branch_ts ON runs(branch, ts, seq);
CREATE INDEX IF NOT EXISTS idx_stats_metric ON metric_stats(metric, stat);
"""


def _esc(val):
    return html.escape(str(val), quote=True)


def _is_labelled(name):
    i = name.find("{")
    return i > 0 and name.endswith("}")


def _extract_metric_stats(m):
    kind = m.get("kind", "")
    out = []
    if kind in ("hist", "span", "gauge"):
        for k in ("count", "mean", "p50", "p90", "p99", "p999", "min", "max"):
            if isinstance(m.get(k), (int, float)):
                out.append((k, float(m[k])))
        if kind == "span":
            for k in ("outstanding_max", "aborted", "unmatched", "reorders"):
                if isinstance(m.get(k), (int, float)):
                    out.append((k, float(m[k])))
    elif kind == "rate":
        for k in ("total", "per_tick", "peak", "min", "capacity", "efficiency"):
            if isinstance(m.get(k), (int, float)):
                out.append((k, float(m[k])))
        if isinstance(m.get("efficiency"), (int, float)):
            out.append(("efficiency_pct", float(m["efficiency"]) * 100.0))
    elif kind == "bins":
        raw_bins = m.get("bins")
        if raw_bins is None:
            raw_bins = {
                k: v
                for k, v in m.items()
                if k not in ("name", "kind", "total") and isinstance(v, (int, float))
            }
        tot = float(m.get("total", sum(raw_bins.values())))
        out.append(("total", tot))
        if tot > 0:
            stall_sum = 0.0
            non_active_idle = 0.0
            has_active_or_idle = False
            for bk, bv in raw_bins.items():
                pct_v = (float(bv) / tot) * 100.0
                out.append((f"pct.{bk}", pct_v))
                kl = bk.lower()
                if kl in ("active", "idle", "transfer", "grant", "empty"):
                    has_active_or_idle = True
                else:
                    non_active_idle += pct_v
                if any(tok in kl for tok in ("stall", "bp", "backpressure", "starv", "wait", "block", "bubble")):
                    stall_sum += pct_v
            if stall_sum == 0.0 and has_active_or_idle:
                stall_sum = non_active_idle
            out.append(("stall_pct", stall_sum))
    elif kind in ("counter", "ratio"):
        if isinstance(m.get("value"), (int, float)):
            out.append(("value", float(m["value"])))
    return out


def init_db(conn):
    """Initialize SQLite tables and indexes on connection conn if not already present."""
    conn.executescript(SCHEMA_SQL)


def ingest_report(db_path, report_path, commit_sha, branch, tag="default", ts=None):
    """Ingest a std_perf/dv_perf JSON report into SQLite store idempotently on (commit, tag, metric, stat)."""
    rep = perf_diff.load(report_path)
    schema = rep.get("schema")
    assert schema in VALID_SCHEMAS, f"{report_path}: unsupported schema {schema!r}"
    ts_str = ts or datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    db_dir = os.path.dirname(os.path.abspath(db_path))
    if db_dir:
        os.makedirs(db_dir, exist_ok=True)

    rows_written = 0
    with contextlib.closing(sqlite3.connect(db_path)) as conn:
        init_db(conn)
        conn.execute(
            """
            INSERT INTO runs(commit_sha, tag, branch, ts, schema_ver)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(commit_sha, tag) DO UPDATE SET
                branch = excluded.branch,
                ts = excluded.ts,
                schema_ver = excluded.schema_ver
            """,
            (commit_sha, tag, branch, ts_str, schema),
        )

        stat_rows = []
        for m in rep.get("metrics", []):
            mname = m["name"]
            kind = m.get("kind", "")
            for stat_name, val in _extract_metric_stats(m):
                stat_rows.append((commit_sha, tag, mname, kind, stat_name, val))
        for reg in rep.get("regions", []):
            rname = reg.get("name", "")
            for rm in reg.get("metrics", []):
                mname = f"{rname}/{rm['name']}"
                kind = rm.get("kind", "")
                for stat_name, val in _extract_metric_stats(rm):
                    stat_rows.append((commit_sha, tag, mname, kind, stat_name, val))

        conn.executemany(
            """
            INSERT INTO metric_stats(commit_sha, tag, metric, kind, stat, value)
            VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT(commit_sha, tag, metric, stat) DO UPDATE SET
                kind = excluded.kind,
                value = excluded.value
            """,
            stat_rows,
        )
        rows_written = len(stat_rows)
        conn.commit()
    return rows_written


def _detect_step_regressions(commits, series_by_stat, kind, threshold=5.0):
    events = []
    if kind in ("hist", "span"):
        watch = [("p99", 1, False), ("p50", 1, False)]
    elif kind == "rate":
        watch = [("per_tick", -1, False), ("efficiency_pct", -1, False)]
    elif kind == "bins":
        watch = [("stall_pct", 1, True)]
    else:
        return events

    seen_idx = set()
    for stat, sign, abs_points in watch:
        vals = series_by_stat.get(stat)
        if not vals:
            continue
        for idx in range(1, len(commits)):
            prev_v = vals[idx - 1]
            curr_v = vals[idx]
            if prev_v is None or curr_v is None:
                continue
            if abs_points:
                delta_pct = curr_v - prev_v
                worse = (sign * delta_pct) > threshold
            else:
                if abs(prev_v) < 1e-12:
                    continue
                if kind in ("hist", "span") and abs(curr_v - prev_v) <= 1.0:
                    continue
                delta_pct = ((curr_v - prev_v) / abs(prev_v)) * 100.0
                worse = (sign * delta_pct) > threshold
            if worse and idx not in seen_idx:
                seen_idx.add(idx)
                events.append({
                    "idx": idx,
                    "prev_commit": commits[idx - 1]["commit_sha"],
                    "commit": commits[idx]["commit_sha"],
                    "stat": stat,
                    "prev": prev_v,
                    "curr": curr_v,
                    "delta_pct": delta_pct,
                    "is_points": abs_points,
                })
    return events


def render_trend_svg(title, commits, series_specs, step_events, unit="", width=540, height=185):
    """Render a multi-series commit-over-commit SVG line chart with step-change regression callouts."""
    pad_l, pad_r, pad_t, pad_b = 46, 18, 20, 34
    plot_w = width - pad_l - pad_r
    plot_h = height - pad_t - pad_b
    n = len(commits)
    if n == 0:
        return '<span class="muted">No commits</span>'

    all_vals = [
        v
        for _lbl, _col, vals in series_specs
        for v in vals
        if v is not None and not math.isnan(v) and not math.isinf(v)
    ]
    if not all_vals:
        return '<span class="muted">No data points</span>'

    vmin = min(0.0, min(all_vals))
    vmax = max(all_vals)
    if vmax <= vmin:
        vmax = vmin + 1.0
    span_y = (vmax - vmin) * 1.12

    def x_at(i):
        if n == 1:
            return pad_l + plot_w * 0.5
        return pad_l + (i / (n - 1)) * plot_w

    def y_at(v):
        return pad_t + plot_h * (1.0 - ((v - vmin) / span_y))

    grids = []
    for g in range(4):
        frac = g / 3.0
        yv = vmin + span_y * frac
        yp = pad_t + plot_h * (1.0 - frac)
        lbl = f"{yv:.1f}{unit}" if abs(yv) < 100 else f"{yv:,.0f}{unit}"
        grids.append(
            f'<line x1="{pad_l}" y1="{yp:.1f}" x2="{width - pad_r}" y2="{yp:.1f}" '
            f'stroke="#1e293b" stroke-width="1"/>'
            f'<text x="{pad_l - 5}" y="{yp + 3:.1f}" text-anchor="end" class="svg-lbl">{_esc(lbl)}</text>'
        )

    x_labels = []
    stride = max(1, (n + 7) // 8)
    for i, c in enumerate(commits):
        if i % stride == 0 or i == n - 1:
            xp = x_at(i)
            sha_short = c["commit_sha"][:7]
            x_labels.append(
                f'<text x="{xp:.1f}" y="{height - 10}" text-anchor="middle" class="svg-lbl">{_esc(sha_short)}</text>'
            )

    step_marks = []
    for ev in step_events:
        idx = ev["idx"]
        xp = x_at(idx)
        yp = y_at(ev["curr"])
        d_txt = f"{ev['delta_pct']:+.1f} pts" if ev["is_points"] else f"{ev['delta_pct']:+.1f}%"
        step_marks.append(
            f'<line x1="{xp:.1f}" y1="{pad_t}" x2="{xp:.1f}" y2="{pad_t + plot_h}" '
            f'stroke="#ef4444" stroke-dasharray="3,2" stroke-width="1.3"/>'
            f'<circle cx="{xp:.1f}" cy="{yp:.1f}" r="5.5" fill="none" stroke="#ef4444" stroke-width="2">'
            f"<title>REGRESSION at {_esc(ev['commit'][:8])}: {_esc(ev['stat'])} {d_txt}</title></circle>"
            f'<text x="{xp:.1f}" y="{pad_t - 5}" text-anchor="middle" fill="#f87171" font-size="9" font-weight="700">'
            f"{_esc(d_txt)}</text>"
        )

    lines = []
    legend = []
    for s_label, color, vals in series_specs:
        pts = []
        dots = []
        for i, v in enumerate(vals):
            if v is None:
                continue
            xp, yp = x_at(i), y_at(v)
            pts.append(f"{xp:.1f},{yp:.1f}")
            sha = commits[i]["commit_sha"][:8]
            dots.append(
                f'<circle cx="{xp:.1f}" cy="{yp:.1f}" r="2.8" fill="{color}">'
                f"<title>{_esc(sha)} ({_esc(commits[i]['tag'])}): {_esc(s_label)} = {v:.4g}{_esc(unit)}</title></circle>"
            )
        if len(pts) == 1:
            x0, y0 = pts[0].split(",")
            pts = [f"{pad_l:.1f},{y0}", f"{pad_l + plot_w:.1f},{y0}"]
        if pts:
            lines.append(f'<polyline fill="none" stroke="{color}" stroke-width="2.0" points="{" ".join(pts)}"/>')
            lines.extend(dots)
            legend.append(f'<span class="legend-chip"><i style="background:{color}"></i>{_esc(s_label)}</span>')

    svg = (
        f'<svg class="chart-svg" viewBox="0 0 {width} {height}" width="100%" height="{height}" '
        f'role="img" aria-label="Trend chart for {_esc(title)}">'
        f'{"".join(grids)}'
        f'{"".join(step_marks)}'
        f'{"".join(lines)}'
        f'{"".join(x_labels)}'
        f"</svg>"
    )
    return (
        f'<div class="trend-card">'
        f'<div class="trend-hdr"><span class="mono"><strong>{_esc(title)}</strong></span>'
        f'<div class="legend-inline">{"".join(legend)}</div></div>'
        f"{svg}</div>"
    )


def generate_trend_html(db_path, output_path="perf_trends.html", branch=None, limit=30, tag=None, threshold=5.0):
    """Query SQLite regression history at db_path and write standalone zero-CDN HTML5 trend dashboard."""
    with contextlib.closing(sqlite3.connect(db_path)) as conn:
        init_db(conn)
        clauses = []
        params = []
        if branch:
            clauses.append("branch = ?")
            params.append(branch)
        if tag:
            clauses.append("tag = ?")
            params.append(tag)
        where_sql = ("WHERE " + " AND ".join(clauses)) if clauses else ""
        cur = conn.execute(
            f"SELECT commit_sha, tag, branch, ts, seq FROM runs {where_sql} ORDER BY ts DESC, seq DESC LIMIT ?",
            (*params, int(limit)),
        )
        raw_runs = cur.fetchall()
        raw_runs.reverse()
        commits = [
            {"commit_sha": r[0], "tag": r[1], "branch": r[2], "ts": r[3], "seq": r[4]}
            for r in raw_runs
        ]

        data_map = {}
        metric_kinds = {}
        if commits:
            key_set = {(c["commit_sha"], c["tag"]) for c in commits}
            cur_s = conn.execute("SELECT commit_sha, tag, metric, kind, stat, value FROM metric_stats")
            for c_sha, c_tag, metric, kind, stat, val in cur_s:
                if (c_sha, c_tag) not in key_set:
                    continue
                if _is_labelled(metric) or "/" in metric:
                    continue
                metric_kinds[metric] = kind
                data_map.setdefault(metric, {}).setdefault(stat, {})[(c_sha, c_tag)] = float(val)

    def build_series(metric, stat):
        s_dict = data_map.get(metric, {}).get(stat, {})
        return [s_dict.get((c["commit_sha"], c["tag"])) for c in commits]

    lat_cards = []
    bw_cards = []
    stall_cards = []
    all_regressions = []

    for metric in sorted(metric_kinds):
        kind = metric_kinds[metric]
        stats_for_m = {st: build_series(metric, st) for st in data_map.get(metric, {})}
        ev_list = _detect_step_regressions(commits, stats_for_m, kind, threshold=threshold)
        for ev in ev_list:
            all_regressions.append((metric, kind, ev))

        if kind in ("hist", "span") and ("p50" in stats_for_m or "p99" in stats_for_m):
            specs = []
            if "p50" in stats_for_m:
                specs.append(("p50", "#38bdf8", stats_for_m["p50"]))
            if "p99" in stats_for_m:
                specs.append(("p99", "#f97316", stats_for_m["p99"]))
            lat_cards.append(render_trend_svg(metric, commits, specs, ev_list))
        elif kind == "rate" and "per_tick" in stats_for_m:
            specs = [("per_tick", "#10b981", stats_for_m["per_tick"])]
            bw_cards.append(render_trend_svg(metric, commits, specs, ev_list))
            if "efficiency_pct" in stats_for_m:
                eff_specs = [("efficiency %", "#3b82f6", stats_for_m["efficiency_pct"])]
                bw_cards.append(render_trend_svg(f"{metric} (efficiency %)", commits, eff_specs, [], unit="%"))
        elif kind == "bins" and "stall_pct" in stats_for_m:
            specs = [("stall %", "#f59e0b", stats_for_m["stall_pct"])]
            stall_cards.append(render_trend_svg(metric, commits, specs, ev_list, unit="%"))

    reg_rows_html = []
    for metric, kind, ev in all_regressions:
        d_txt = f"{ev['delta_pct']:+.2f} pts" if ev["is_points"] else f"{ev['delta_pct']:+.2f}%"
        reg_rows_html.append(
            f"<tr>"
            f'<td class="mono"><span class="pill pill-bad">STEP REGRESSION</span></td>'
            f'<td class="mono">{_esc(ev["prev_commit"][:8])} &rarr; <strong>{_esc(ev["commit"][:8])}</strong></td>'
            f'<td class="mono">{_esc(metric)}</td>'
            f"<td>{_esc(ev['stat'])}</td>"
            f'<td class="num">{ev["prev"]:.4g}</td>'
            f'<td class="num">{ev["curr"]:.4g}</td>'
            f'<td class="num bad-cell">{_esc(d_txt)}</td>'
            f"</tr>"
        )

    commit_rows_html = []
    for idx, c in enumerate(commits):
        commit_rows_html.append(
            f"<tr>"
            f'<td class="num">{idx + 1}</td>'
            f'<td class="mono"><strong>{_esc(c["commit_sha"][:10])}</strong></td>'
            f'<td class="mono">{_esc(c["branch"])}</td>'
            f'<td class="mono">{_esc(c["tag"])}</td>'
            f'<td class="mono muted">{_esc(c["ts"])}</td>'
            f"</tr>"
        )

    branch_lbl = branch or "all branches"
    status_cls = "pill-bad" if all_regressions else "pill-good"
    status_txt = f"{len(all_regressions)} step regressions" if all_regressions else "0 step regressions"

    doc = f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>std_perf Regression Trends ({_esc(branch_lbl)})</title>
<style>
  :root {{
    --bg: #0b1120;
    --panel: #111827;
    --border: #26334d;
    --text: #e2e8f0;
    --muted: #94a3b8;
  }}
  * {{ box-sizing: border-box; }}
  body {{
    margin: 0;
    padding: 20px 26px 48px;
    background: var(--bg);
    color: var(--text);
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    font-size: 13px;
  }}
  header {{
    display: flex;
    justify-content: space-between;
    align-items: center;
    padding-bottom: 14px;
    border-bottom: 1px solid var(--border);
    margin-bottom: 18px;
  }}
  h1 {{ margin: 0; font-size: 20px; }}
  h2 {{ margin: 0 0 10px 0; font-size: 15px; }}
  .panel {{
    background: var(--panel);
    border: 1px solid var(--border);
    border-radius: 8px;
    padding: 14px 16px;
    margin-bottom: 18px;
  }}
  .chart-grid {{
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(460px, 1fr));
    gap: 14px;
  }}
  .trend-card {{
    background: #0f172a;
    border: 1px solid #1e293b;
    border-radius: 6px;
    padding: 10px 12px;
  }}
  .trend-hdr {{
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin-bottom: 6px;
    font-size: 12px;
  }}
  .chart-svg {{ display: block; background: #0b1324; border-radius: 4px; border: 1px solid #1e293b; }}
  .svg-lbl {{ fill: #94a3b8; font-size: 9px; font-family: ui-monospace, monospace; }}
  .legend-inline {{ display: flex; gap: 10px; font-size: 11px; }}
  .legend-chip i {{
    display: inline-block;
    width: 9px;
    height: 9px;
    border-radius: 2px;
    margin-right: 4px;
  }}
  table {{ width: 100%; border-collapse: collapse; font-size: 12px; }}
  th, td {{ padding: 6px 8px; border-bottom: 1px solid #1e293b; text-align: left; }}
  th {{ color: var(--muted); text-transform: uppercase; font-size: 11px; background: #0f172a; }}
  td.num, th.num {{ text-align: right; font-variant-numeric: tabular-nums; }}
  td.bad-cell {{ color: #f87171; font-weight: 700; }}
  .mono {{ font-family: ui-monospace, SFMono-Regular, Menlo, monospace; }}
  .muted {{ color: var(--muted); }}
  .pill {{ display: inline-block; padding: 2px 8px; border-radius: 999px; font-size: 11px; font-weight: 600; }}
  .pill-good {{ background: rgba(16, 185, 129, 0.16); color: #34d399; border: 1px solid rgba(16, 185, 129, 0.4); }}
  .pill-bad {{ background: rgba(239, 68, 68, 0.16); color: #f87171; border: 1px solid rgba(239, 68, 68, 0.45); }}
</style>
</head>
<body>
  <header>
    <div>
      <h1>std_perf Commit-Over-Commit Regression Trends</h1>
      <div class="muted">Branch: <span class="mono">{_esc(branch_lbl)}</span> &bull; Commits plotted: {len(commits)} &bull; Step threshold: &gt;{threshold:.1f}%</div>
    </div>
    <div>
      <span class="pill {status_cls}">{_esc(status_txt)}</span>
    </div>
  </header>

  <section class="panel" id="trend-regressions">
    <h2>Step-Change Regression Highlights ({len(all_regressions)})</h2>
    <table>
      <thead>
        <tr>
          <th>Status</th>
          <th>Commit Step</th>
          <th>Metric</th>
          <th>Stat</th>
          <th class="num">Prev</th>
          <th class="num">Curr</th>
          <th class="num">Delta</th>
        </tr>
      </thead>
      <tbody>
        {"".join(reg_rows_html) if reg_rows_html else '<tr><td colspan="7" class="muted">No step-change regressions detected across plotted commits</td></tr>'}
      </tbody>
    </table>
  </section>

  <section class="panel" id="trend-latency">
    <h2>Latency Trends (p50 &amp; p99)</h2>
    <div class="chart-grid">
      {"".join(lat_cards) if lat_cards else '<div class="muted">No latency metrics in history</div>'}
    </div>
  </section>

  <section class="panel" id="trend-bandwidth">
    <h2>Bandwidth &amp; Efficiency Trends</h2>
    <div class="chart-grid">
      {"".join(bw_cards) if bw_cards else '<div class="muted">No rate metrics in history</div>'}
    </div>
  </section>

  <section class="panel" id="trend-stall">
    <h2>Stall Attribution Trends (Stall %)</h2>
    <div class="chart-grid">
      {"".join(stall_cards) if stall_cards else '<div class="muted">No cycle attribution (bins) metrics in history</div>'}
    </div>
  </section>

  <section class="panel" id="trend-commits">
    <h2>Plotted Commit History ({len(commits)})</h2>
    <table>
      <thead><tr><th class="num">#</th><th>Commit</th><th>Branch</th><th>Tag</th><th>Timestamp</th></tr></thead>
      <tbody>{"".join(commit_rows_html) if commit_rows_html else '<tr><td colspan="5" class="muted">Empty database</td></tr>'}</tbody>
    </table>
  </section>
</body>
</html>
"""
    out_dir = os.path.dirname(os.path.abspath(output_path))
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)
    with open(output_path, "w", encoding="utf-8") as f:
        f.write(doc)
    return output_path, len(all_regressions)


def generate_pr_markdown(base_path, new_path, threshold=5.0, min_abs=0.0, output_path=None):
    """Compare BASE.json and NEW.json, format a GitHub/GitLab PR Markdown table, and return (md, exit_code)."""
    rb = perf_diff.load(base_path)
    rn = perf_diff.load(new_path)
    assert rb.get("schema") in VALID_SCHEMAS, f"baseline has unknown schema {rb.get('schema')!r}"
    assert rn.get("schema") in VALID_SCHEMAS, f"candidate has unknown schema {rn.get('schema')!r}"

    mb_map = perf_diff.metrics(rb)
    mn_map = perf_diff.metrics(rn)

    table_rows = []
    regress_cnt = 0
    improved_cnt = 0
    pass_cnt = 0

    for name in sorted(set(mb_map) & set(mn_map)):
        if _is_labelled(name):
            continue
        mb, mn = mb_map[name], mn_map[name]
        kind = mn.get("kind", "")
        gate_stats = perf_diff.GATE.get(kind, [])
        for stat, sign in gate_stats:
            if stat not in mb or stat not in mn:
                continue
            vb, vn = float(mb[stat]), float(mn[stat])
            abs_diff = abs(vn - vb)
            floor = min_abs if (kind not in ("ratio", "rate") and stat != "efficiency") else 0.0
            change = ((vn - vb) / abs(vb) * 100.0) if vb != 0.0 else (0.0 if vn == 0.0 else math.inf)
            if abs_diff > floor and abs(change) > threshold:
                if sign * change > 0:
                    status = "REGRESSION"
                    regress_cnt += 1
                else:
                    status = "IMPROVED"
                    improved_cnt += 1
            else:
                status = "PASS"
                pass_cnt += 1
            c_txt = f"{change:+.2f}%" if not math.isinf(change) else "inf"
            table_rows.append((status, name, kind, stat, f"{vb:.4g}", f"{vn:.4g}", c_txt))

    gb = {r["name"]: r for r in rb.get("regions", [])}
    gn = {r["name"]: r for r in rn.get("regions", [])}
    for rname in sorted(set(gb) & set(gn)):
        rmb = {m["name"]: m for m in gb[rname].get("metrics", [])}
        rmn = {m["name"]: m for m in gn[rname].get("metrics", [])}
        for mname in sorted(set(rmb) & set(rmn)):
            mb, mn = rmb[mname], rmn[mname]
            kind = mn.get("kind", "")
            for stat, sign in perf_diff.GATE.get(kind, []):
                if stat not in mb or stat not in mn:
                    continue
                vb, vn = float(mb[stat]), float(mn[stat])
                abs_diff = abs(vn - vb)
                floor = min_abs if (kind not in ("ratio", "rate") and stat != "efficiency") else 0.0
                change = ((vn - vb) / abs(vb) * 100.0) if vb != 0.0 else (0.0 if vn == 0.0 else math.inf)
                if abs_diff > floor and abs(change) > threshold:
                    if sign * change > 0:
                        status = "REGRESSION"
                        regress_cnt += 1
                    else:
                        status = "IMPROVED"
                        improved_cnt += 1
                else:
                    status = "PASS"
                    pass_cnt += 1
                c_txt = f"{change:+.2f}%" if not math.isinf(change) else "inf"
                table_rows.append((status, f"{rname}/{mname}", kind, stat, f"{vb:.4g}", f"{vn:.4g}", c_txt))

    overall = "REGRESSION" if regress_cnt > 0 else "PASS"
    lines = [
        f"## Performance Gate Summary: **{overall}**",
        "",
        f"- **Threshold**: `{threshold:.1f}%`",
        f"- **Regressions**: `{regress_cnt}` | **Improved**: `{improved_cnt}` | **Pass**: `{pass_cnt}`",
        "",
        "| Status | Metric | Kind | Stat | Baseline | Candidate | Delta % |",
        "| :--- | :--- | :--- | :--- | ---: | ---: | ---: |",
    ]
    for status, mname, kind, stat, vb_s, vn_s, c_s in table_rows:
        lines.append(f"| **{status}** | `{mname}` | `{kind}` | `{stat}` | {vb_s} | {vn_s} | {c_s} |")
    if not table_rows:
        lines.append("| **PASS** | *(no shared gating metrics)* | - | - | - | - | 0.00% |")
    md = "\n".join(lines) + "\n"

    if output_path:
        out_dir = os.path.dirname(os.path.abspath(output_path))
        if out_dir:
            os.makedirs(out_dir, exist_ok=True)
        with open(output_path, "w", encoding="utf-8") as f:
            f.write(md)

    return md, (1 if regress_cnt > 0 else 0)


def main(argv=None):
    """CLI entry point for std_perf_trend.py."""
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_ing = sub.add_parser("ingest", help="Ingest a JSON report into SQLite history store")
    p_ing.add_argument("--db", required=True, help="Path to SQLite database file")
    p_ing.add_argument("--commit", required=True, help="Git commit SHA")
    p_ing.add_argument("--branch", required=True, help="Git branch name")
    p_ing.add_argument("--tag", default="default", help="Configuration tag (default: default)")
    p_ing.add_argument("--ts", default=None, help="ISO-8601 timestamp (default: current UTC)")
    p_ing.add_argument("report", metavar="REPORT.json", help="Input std_perf/1 or dv_perf/1 JSON report")

    p_htm = sub.add_parser("html", help="Render standalone zero-CDN multi-commit trend HTML dashboard")
    p_htm.add_argument("--db", required=True, help="Path to SQLite database file")
    p_htm.add_argument("-o", "--output", default="perf_trends.html", help="Output HTML path")
    p_htm.add_argument("--branch", default=None, help="Optional branch filter (e.g. main)")
    p_htm.add_argument("--tag", default=None, help="Optional config tag filter")
    p_htm.add_argument("--limit", type=int, default=30, help="Max recent commits to plot (default: 30)")
    p_htm.add_argument("--threshold", type=float, default=5.0, help="Step-change regression threshold %%")

    p_md = sub.add_parser("markdown", help="Generate GitHub/GitLab PR performance comparison Markdown table")
    p_md.add_argument("base", metavar="BASE.json", help="Baseline JSON report")
    p_md.add_argument("new", metavar="NEW.json", help="Candidate JSON report")
    p_md.add_argument("--threshold", type=float, default=5.0, help="Regression threshold %% (default: 5.0)")
    p_md.add_argument("--min-abs", type=float, default=0.0, help="Minimum absolute shift for non-rate metrics")
    p_md.add_argument("-o", "--output", default=None, help="Optional output Markdown path")

    args = ap.parse_args(argv)
    if args.cmd == "ingest":
        n = ingest_report(args.db, args.report, args.commit, args.branch, tag=args.tag, ts=args.ts)
        print(f"ingested {args.report} (commit={args.commit}, branch={args.branch}, tag={args.tag}) -> {n} stat rows")
        return 0
    if args.cmd == "html":
        out, n_reg = generate_trend_html(
            args.db,
            output_path=args.output,
            branch=args.branch,
            limit=args.limit,
            tag=args.tag,
            threshold=args.threshold,
        )
        print(f"wrote trend dashboard -> {out} ({n_reg} step regressions)")
        return 0
    md, rc = generate_pr_markdown(
        args.base,
        args.new,
        threshold=args.threshold,
        min_abs=args.min_abs,
        output_path=args.output,
    )
    if args.output:
        print(f"wrote PR markdown -> {args.output} (exit={rc})")
    else:
        sys.stdout.write(md)
    return rc


if __name__ == "__main__":
    sys.exit(main())
