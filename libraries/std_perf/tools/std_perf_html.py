#!/usr/bin/env python3
"""Single-file, zero-CDN HTML5 performance dashboard generator for std_perf JSON reports.

Usage:
  python3 tools/std_perf_html.py INPUT.json [-o perf_dashboard.html] [--baseline BASE.json]
                                 [--trace TRACE.json] [--title "SoC Performance Dashboard"]
"""

import argparse
import html
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import std_perf_diff as perf_diff  # noqa: E402

VALID_SCHEMAS = ("std_perf/1", "dv_perf/1")

BIN_PALETTE = [
    "#10b981",  # active / ok (emerald)
    "#f59e0b",  # stall / backpressure (amber)
    "#ef4444",  # error / bubbles / starve (red)
    "#3b82f6",  # read / info (blue)
    "#8b5cf6",  # write / credit (violet)
    "#06b6d4",  #cyan
    "#64748b",  # idle / neutral (slate)
    "#ec4899",  # pink
]


def _esc(val):
    return html.escape(str(val), quote=True)


def _fmt_num(val, digits=2):
    if val is None:
        return "-"
    if isinstance(val, int):
        return f"{val:,}"
    if isinstance(val, float):
        if math.isnan(val) or math.isinf(val):
            return str(val)
        if abs(val - round(val)) < 1e-9 and abs(val) < 1e15:
            return f"{int(round(val)):,}"
        if abs(val) >= 1000.0:
            return f"{val:,.1f}"
        if abs(val) >= 1.0:
            return f"{val:.{digits}f}"
        if val == 0.0:
            return "0"
        return f"{val:.4f}"
    return str(val)


def _split_labels(name):
    i = name.find("{")
    if i > 0 and name.endswith("}"):
        base = name[:i]
        raw = name[i + 1 : -1]
        tags = [p.strip() for p in raw.split(",") if p.strip()]
        return base, tags
    return name, []


def _prefix_and_leaf(base):
    if "." in base:
        idx = base.rfind(".")
        return base[:idx], base[idx + 1 :]
    return "", base


def compute_littles_law(rep):
    """Compute Little's Law health checks L / (lambda * W) from span littles_ratio or prefix groups."""
    results = []
    seen_spans = set()

    # 1. Direct C-core span littles_ratio (outstanding_mean / (throughput * mean))
    for m in rep.get("metrics", []):
        if m.get("kind") != "span":
            continue
        base, tags = _split_labels(m["name"])
        if tags or "littles_ratio" not in m:
            continue
        seen_spans.add(base)
        count = int(m.get("count", 0))
        unmatched = int(m.get("unmatched", 0))
        l_val = float(m.get("outstanding_mean", 0.0))
        lam = float(m.get("throughput", 0.0))
        w_val = float(m.get("mean", 0.0))
        ratio = float(m.get("littles_ratio", 0.0))
        if unmatched > 0:
            results.append({
                "scope": base,
                "status": "IN_FLIGHT",
                "L": l_val,
                "lambda": lam,
                "W": w_val,
                "ratio": ratio,
                "unmatched": unmatched,
                "detail": f"{unmatched} unmatched ends recorded",
            })
        elif count > 0 and ratio > 0.0:
            ok = 0.95 <= ratio <= 1.05
            results.append({
                "scope": base,
                "status": "OK" if ok else "WARN",
                "L": l_val,
                "lambda": lam,
                "W": w_val,
                "ratio": ratio,
                "unmatched": 0,
                "detail": "0.95..1.05 invariant satisfied" if ok else "Outside 0.95..1.05 tolerance",
            })

    # 2. Prefix-paired (gauge, rate, span) groups when span has no inline littles_ratio
    by_prefix = {}
    for m in rep.get("metrics", []):
        base, tags = _split_labels(m["name"])
        if tags:
            continue
        pfx, leaf = _prefix_and_leaf(base)
        by_prefix.setdefault(pfx, {})[leaf] = m

    gauge_names = ("occupancy", "occ", "in_use", "depth", "level", "qdepth")
    span_names = ("sojourn", "hold", "lat", "latency")
    rate_names = ("out", "free", "bytes", "in", "alloc", "bw", "throughput", "req")

    for pfx, group in sorted(by_prefix.items()):
        g = next((group[k] for k in gauge_names if k in group and group[k]["kind"] == "gauge"), None)
        if g is None:
            gauges = [m for m in group.values() if m["kind"] == "gauge"]
            g = gauges[0] if len(gauges) == 1 else None

        s = next((group[k] for k in span_names if k in group and group[k]["kind"] == "span"), None)
        if s is None:
            spans = [m for m in group.values() if m["kind"] == "span"]
            s = spans[0] if len(spans) == 1 else None

        r = next((group[k] for k in rate_names if k in group and group[k]["kind"] == "rate"), None)
        if r is None:
            rates = [m for m in group.values() if m["kind"] == "rate"]
            r = rates[0] if len(rates) == 1 else None

        if g is None or s is None or r is None or s["name"] in seen_spans:
            continue

        count = int(s.get("count", 0))
        unmatched = int(s.get("unmatched", 0))
        l_val = float(g.get("mean", 0.0))
        w_val = float(s.get("mean", 0.0))
        lam = r.get("per_tick")
        if lam is None:
            win_ticks = float(r.get("window", 0)) * float(r.get("windows", 0))
            lam = (float(r.get("total", 0.0)) / win_ticks) if win_ticks > 0 else 0.0
        else:
            lam = float(lam)

        scope = pfx if pfx else "root"
        expected_l = lam * w_val
        if unmatched > 0:
            results.append({
                "scope": scope,
                "status": "IN_FLIGHT",
                "L": l_val,
                "lambda": lam,
                "W": w_val,
                "ratio": (l_val / expected_l) if expected_l > 0 else 0.0,
                "unmatched": unmatched,
                "detail": f"{unmatched} open spans at ROI end",
            })
        elif count > 0 and expected_l > 0.0:
            ratio = l_val / expected_l
            ok = 0.95 <= ratio <= 1.05
            results.append({
                "scope": scope,
                "status": "OK" if ok else "WARN",
                "L": l_val,
                "lambda": lam,
                "W": w_val,
                "ratio": ratio,
                "unmatched": 0,
                "detail": "0.95..1.05 invariant satisfied" if ok else "Outside 0.95..1.05 tolerance",
            })
    return results


def render_hist_cdf_svg(metric, width=280, height=74):
    """Render an inline SVG showing log2 histogram bars and overlaid cumulative CDF curve."""
    buckets = metric.get("buckets") or []
    total = int(metric.get("count", 0))
    if not buckets or total <= 0:
        return '<span class="muted">no bucket samples</span>'

    pad_l, pad_r, pad_t, pad_b = 6, 6, 6, 16
    plot_w = width - pad_l - pad_r
    plot_h = height - pad_t - pad_b
    n = len(buckets)
    max_cnt = max(int(b[2]) for b in buckets) or 1
    step = plot_w / max(n, 1)
    bar_w = max(2.0, min(18.0, step - 1.5))

    rects = []
    cdf_pts = []
    running = 0
    for idx, (lo, hi, cnt) in enumerate(buckets):
        cnt_i = int(cnt)
        running += cnt_i
        bh = (cnt_i / max_cnt) * plot_h
        x = pad_l + idx * step + (step - bar_w) * 0.5
        y = pad_t + (plot_h - bh)
        label = f"[{lo}]" if lo == hi else f"[{lo}..{hi}]"
        pct_cum = (running / total) * 100.0
        rects.append(
            f'<rect x="{x:.1f}" y="{y:.1f}" width="{bar_w:.1f}" height="{max(1.0, bh):.1f}" '
            f'rx="1.5" fill="#38bdf8" fill-opacity="0.78">'
            f"<title>{_esc(label)}: {cnt_i:,} ({cnt_i * 100.0 / total:.1f}%, cum {pct_cum:.1f}%)</title></rect>"
        )
        cx = pad_l + (idx + 0.5) * step
        cy = pad_t + plot_h * (1.0 - running / total)
        cdf_pts.append(f"{cx:.1f},{cy:.1f}")

    if len(cdf_pts) == 1:
        x0, y0 = cdf_pts[0].split(",")
        cdf_pts = [f"{pad_l:.1f},{y0}", f"{pad_l + plot_w:.1f},{y0}"]

    lo_first = buckets[0][0]
    hi_last = buckets[-1][1]
    p99_y = pad_t + plot_h * 0.01
    p50_y = pad_t + plot_h * 0.50

    return (
        f'<svg class="chart-svg" viewBox="0 0 {width} {height}" width="{width}" height="{height}" '
        f'role="img" aria-label="Histogram and CDF for {_esc(metric["name"])}">'
        f'<line x1="{pad_l}" y1="{p50_y:.1f}" x2="{width - pad_r}" y2="{p50_y:.1f}" '
        f'stroke="#334155" stroke-dasharray="2,2" stroke-width="0.8"/>'
        f'<line x1="{pad_l}" y1="{p99_y:.1f}" x2="{width - pad_r}" y2="{p99_y:.1f}" '
        f'stroke="#f59e0b" stroke-dasharray="2,2" stroke-width="0.7" stroke-opacity="0.6"/>'
        f'{"".join(rects)}'
        f'<polyline fill="none" stroke="#f97316" stroke-width="1.8" points="{" ".join(cdf_pts)}"/>'
        f'<text x="{pad_l}" y="{height - 3}" class="svg-lbl">{_esc(lo_first)}</text>'
        f'<text x="{width * 0.5:.1f}" y="{height - 3}" text-anchor="middle" class="svg-lbl">log2 bins + CDF</text>'
        f'<text x="{width - pad_r}" y="{height - 3}" text-anchor="end" class="svg-lbl">{_esc(hi_last)}</text>'
        f"</svg>"
    )


def render_sparkline_svg(metric, width=300, height=68):
    """Render an inline SVG area sparkline for a rate metric with keep_series=1."""
    series = metric.get("series") or []
    if not series:
        return '<span class="muted">series not recorded (set keep_series=1)</span>'

    pad_l, pad_r, pad_t, pad_b = 6, 6, 8, 15
    plot_w = width - pad_l - pad_r
    plot_h = height - pad_t - pad_b
    win = float(metric.get("window", 1) or 1)
    vals = [float(v) / win for v in series]
    vmax = max(vals) if vals else 1.0
    vmin = min(vals) if vals else 0.0
    cap = float(metric.get("capacity", 0.0) or 0.0)
    top = max(vmax, cap, 1e-9)

    n = len(vals)
    pts = []
    dots = []
    for idx, v in enumerate(vals):
        x = pad_l + (idx / max(n - 1, 1)) * plot_w if n > 1 else pad_l + plot_w * 0.5
        y = pad_t + plot_h * (1.0 - (v / top))
        pts.append((x, y))
        if n <= 60 or idx % max(1, n // 40) == 0:
            dots.append(
                f'<circle cx="{x:.1f}" cy="{y:.1f}" r="2.0" fill="#10b981">'
                f"<title>win {idx}: {v:.4f}/tick</title></circle>"
            )

    if len(pts) == 1:
        pts = [(pad_l, pts[0][1]), (pad_l + plot_w, pts[0][1])]

    poly = " ".join(f"{x:.1f},{y:.1f}" for x, y in pts)
    area = (
        f"{pts[0][0]:.1f},{pad_t + plot_h:.1f} "
        + poly
        + f" {pts[-1][0]:.1f},{pad_t + plot_h:.1f}"
    )

    cap_line = ""
    if cap > 0:
        cy = pad_t + plot_h * (1.0 - min(1.0, cap / top))
        cap_line = (
            f'<line x1="{pad_l}" y1="{cy:.1f}" x2="{width - pad_r}" y2="{cy:.1f}" '
            f'stroke="#f59e0b" stroke-dasharray="3,2" stroke-width="1.0">'
            f"<title>capacity: {cap:.3f}/tick</title></line>"
        )

    return (
        f'<svg class="chart-svg" viewBox="0 0 {width} {height}" width="{width}" height="{height}" '
        f'role="img" aria-label="Bandwidth time series for {_esc(metric["name"])}">'
        f'<polygon points="{area}" fill="#10b981" fill-opacity="0.18"/>'
        f"{cap_line}"
        f'<polyline fill="none" stroke="#10b981" stroke-width="1.8" points="{poly}"/>'
        f'{"".join(dots)}'
        f'<text x="{pad_l}" y="{height - 3}" class="svg-lbl">min {_fmt_num(vmin, 3)}/t</text>'
        f'<text x="{width * 0.5:.1f}" y="{height - 3}" text-anchor="middle" class="svg-lbl">{n} windows</text>'
        f'<text x="{width - pad_r}" y="{height - 3}" text-anchor="end" class="svg-lbl">pk {_fmt_num(vmax, 3)}/t</text>'
        f"</svg>"
    )


def render_bins_svg(metric, width=420, height=34):
    """Render a stacked horizontal SVG cycle-attribution bar for a bins metric."""
    raw_bins = metric.get("bins")
    if raw_bins is None:
        raw_bins = {k: v for k, v in metric.items() if k not in ("name", "kind", "total") and isinstance(v, (int, float))}
    total = float(metric.get("total", sum(raw_bins.values())))
    if total <= 0 or not raw_bins:
        return '<span class="muted">empty cycle attribution</span>'

    x = 0.0
    segs = []
    legend = []
    for idx, (k, v) in enumerate(raw_bins.items()):
        fv = float(v)
        frac = fv / total
        w = frac * width
        color = BIN_PALETTE[idx % len(BIN_PALETTE)]
        if k in ("idle", "empty"):
            color = "#64748b"
        elif k in ("active", "transfer", "grant", "hit"):
            color = "#10b981"
        elif "stall" in k or "bp" in k or "backpressure" in k:
            color = "#f59e0b"
        elif "starv" in k or "miss" in k or "drop" in k or "err" in k:
            color = "#ef4444"
        if w > 0.2:
            segs.append(
                f'<rect x="{x:.1f}" y="2" width="{w:.1f}" height="{height - 6}" fill="{color}">'
                f"<title>{_esc(k)}: {int(fv):,} ({frac * 100.0:.1f}%)</title></rect>"
            )
        x += w
        legend.append(
            f'<span class="legend-chip"><i style="background:{color}"></i>'
            f"{_esc(k)}: <b>{frac * 100.0:.1f}%</b> ({int(fv):,})</span>"
        )

    svg = (
        f'<svg class="stacked-svg" viewBox="0 0 {width} {height}" width="100%" height="{height}" '
        f'preserveAspectRatio="none" role="img" aria-label="Cycle breakdown for {_esc(metric["name"])}">'
        f'<rect x="0" y="2" width="{width}" height="{height - 6}" rx="4" fill="#1e293b"/>'
        f'{"".join(segs)}'
        f"</svg>"
    )
    return f'<div class="bins-wrap">{svg}<div class="legend-row">{"".join(legend)}</div></div>'


def render_gauge_svg(metric, width=260, height=26):
    """Render a horizontal occupancy SVG bar showing mean, p99, and peak gauge depth."""
    gmax = float(metric.get("max", 0.0) or 0.0)
    gmean = float(metric.get("mean", 0.0) or 0.0)
    gp99 = float(metric.get("p99", gmean) or gmean)
    if gmax <= 0.0:
        return '<span class="muted">level = 0</span>'
    mean_w = min(width, max(2.0, (gmean / gmax) * width))
    p99_x = min(width - 1.0, max(1.0, (gp99 / gmax) * width))
    return (
        f'<svg class="gauge-svg" viewBox="0 0 {width} {height}" width="{width}" height="{height}" '
        f'role="img" aria-label="Gauge occupancy for {_esc(metric["name"])}">'
        f'<rect x="0" y="4" width="{width}" height="{height - 8}" rx="4" fill="#1e293b"/>'
        f'<rect x="0" y="4" width="{mean_w:.1f}" height="{height - 8}" rx="4" fill="#8b5cf6" fill-opacity="0.82">'
        f"<title>mean: {_fmt_num(gmean)} / max: {_fmt_num(gmax)}</title></rect>"
        f'<line x1="{p99_x:.1f}" y1="2" x2="{p99_x:.1f}" y2="{height - 2}" stroke="#f59e0b" stroke-width="2">'
        f"<title>p99: {_fmt_num(gp99)}</title></line>"
        f"</svg>"
    )


def _render_trace_panel(trace_events):
    if not trace_events:
        return ""
    opens = {}
    completed = []
    counters = 0
    for ev in trace_events:
        ph = ev.get("ph")
        if ph == "b":
            opens[(ev.get("cat", ""), ev.get("id", 0))] = ev
        elif ph == "e":
            key = (ev.get("cat", ""), ev.get("id", 0))
            st = opens.pop(key, None)
            if st is not None:
                t0 = float(st.get("ts", 0.0))
                t1 = float(ev.get("ts", t0))
                completed.append((t1 - t0, t0, t1, ev.get("name", st.get("name", "span")), ev.get("id", 0)))
        elif ph == "C":
            counters += 1

    completed.sort(key=lambda x: x[0], reverse=True)
    top_spans = completed[:12]
    waterfall = ""
    if top_spans:
        tmin = min(s[1] for s in completed)
        tmax = max(s[2] for s in completed)
        span_w = max(tmax - tmin, 1.0)
        w, row_h = 680, 18
        h = len(top_spans) * row_h + 16
        bars = []
        for idx, (dur, t0, t1, sname, sid) in enumerate(top_spans):
            x = 120 + ((t0 - tmin) / span_w) * (w - 135)
            bw = max(3.0, (dur / span_w) * (w - 135))
            y = 8 + idx * row_h
            bars.append(
                f'<text x="4" y="{y + 12}" class="svg-lbl">{_esc(sname)}#{sid}</text>'
                f'<rect x="{x:.1f}" y="{y + 2}" width="{bw:.1f}" height="12" rx="2" fill="#38bdf8">'
                f"<title>{_esc(sname)} id={sid}: {dur:.2f} us ({t0:.1f}..{t1:.1f})</title></rect>"
            )
        waterfall = (
            f'<svg class="chart-svg" viewBox="0 0 {w} {h}" width="100%" height="{h}" '
            f'role="img" aria-label="Top longest trace spans">{"".join(bars)}</svg>'
        )

    return f"""
    <section class="panel" id="panel-trace">
      <div class="panel-hdr">
        <h2>Trace Event Summary</h2>
        <span class="badge badge-info">{len(trace_events):,} events | {len(completed):,} closed spans | {counters:,} counter samples | {len(opens)} unclosed</span>
      </div>
      {waterfall}
    </section>
    """


def _infer_roi_window(rep, trace_events=None):
    if "roi" in rep and isinstance(rep["roi"], dict):
        t0 = rep["roi"].get("t0", 0)
        t1 = rep["roi"].get("t1", 0)
        return f"{t0:,} .. {t1:,} ({t1 - t0:,} ticks)"
    regs = rep.get("regions") or []
    if regs:
        t0 = min(int(r.get("t0", 0)) for r in regs)
        t1 = max(int(r.get("t1", 0)) for r in regs)
        return f"{t0:,} .. {t1:,} ({len(regs)} regions)"
    max_ticks = 0
    for m in rep.get("metrics", []):
        if m.get("kind") == "rate" and "window" in m and "windows" in m:
            max_ticks = max(max_ticks, int(m["window"]) * int(m["windows"]))
        elif m.get("kind") == "bins" and "total" in m:
            max_ticks = max(max_ticks, int(m["total"]))
    if max_ticks > 0:
        return f"{max_ticks:,} ticks"
    if trace_events:
        ts_vals = [float(e.get("ts", 0.0)) for e in trace_events if "ts" in e]
        if ts_vals:
            return f"{min(ts_vals):.1f} .. {max(ts_vals):.1f} trace ts"
    return "full simulation run"


def _build_delta_map(base_rep, rep):
    if base_rep is None:
        return {}, [], 0
    rows, regress = perf_diff.compare_reports(base_rep, rep, threshold=2.0, min_abs=0.0)
    by_metric = {}
    for mname, stat, vb, vn, change, tag in rows:
        by_metric.setdefault(mname, []).append((stat, vb, vn, change, tag))
    return by_metric, rows, regress


def _render_delta_pills(entries):
    if not entries:
        return '<span class="muted">-</span>'
    out = []
    for stat, _vb, _vn, change, tag in entries[:3]:
        if tag == "REGRESSION":
            cls = "pill-bad"
        elif tag == "improved":
            cls = "pill-good"
        else:
            cls = "pill-neutral"
        sign = "+" if change >= 0 else ""
        val_txt = f"{sign}{change:.1f}%" if not math.isinf(change) else "inf"
        out.append(f'<span class="pill {cls}" title="{_esc(tag)}">{_esc(stat)} {val_txt}</span>')
    return " ".join(out)


def generate_html(rep, baseline=None, trace_events=None, title="std_perf Verification Dashboard"):
    """Generate a complete self-contained zero-CDN HTML5 dashboard string from report dict rep."""
    schema = rep.get("schema")
    assert schema in VALID_SCHEMAS, f"Unsupported report schema: {schema!r}"
    if baseline is not None:
        assert baseline.get("schema") in VALID_SCHEMAS, f"Unsupported baseline schema: {baseline.get('schema')!r}"

    all_metrics = rep.get("metrics", [])
    lat_metrics = [m for m in all_metrics if m.get("kind") in ("hist", "span")]
    rate_metrics = [m for m in all_metrics if m.get("kind") == "rate"]
    bins_metrics = [m for m in all_metrics if m.get("kind") == "bins"]
    gauge_metrics = [m for m in all_metrics if m.get("kind") == "gauge"]
    scalar_metrics = [m for m in all_metrics if m.get("kind") in ("counter", "ratio")]
    regions = rep.get("regions", [])

    littles = compute_littles_law(rep)
    delta_by_metric, delta_rows, regress_cnt = _build_delta_map(baseline, rep)
    improved_cnt = sum(1 for r in delta_rows if r[5] == "improved")

    unmatched_spans = sum(1 for m in lat_metrics if m.get("kind") == "span" and int(m.get("unmatched", 0)) > 0)
    ll_warns = sum(1 for x in littles if x["status"] == "WARN")
    sla_checks = len(lat_metrics) + len(rate_metrics) + len(littles)
    sla_fails = unmatched_spans + ll_warns + regress_cnt
    sla_pass = max(0, sla_checks - sla_fails)

    roi_str = _infer_roi_window(rep, trace_events)
    labelled_cnt = sum(1 for m in all_metrics if _split_labels(m["name"])[1])

    all_tags = sorted({t for m in all_metrics for t in _split_labels(m["name"])[1]})
    tag_buttons = "".join(
        f'<button type="button" class="chip-btn" data-tag="{_esc(t)}" onclick="filterByTag(this)">{_esc(t)}</button>'
        for t in all_tags[:24]
    )

    ll_badges = []
    if littles:
        for item in littles:
            if item["status"] == "OK":
                cls = "pill-good"
                icon = "PASS"
            elif item["status"] == "WARN":
                cls = "pill-bad"
                icon = "WARN"
            else:
                cls = "pill-warn"
                icon = "OPEN"
            ll_badges.append(
                f'<div class="ll-badge {cls}" title="{_esc(item["detail"])}">'
                f'<strong>{_esc(item["scope"])}</strong>: L/(&lambda;&middot;W) = {item["ratio"]:.3f} '
                f'<span class="ll-sub">(L={item["L"]:.2f}, &lambda;={item["lambda"]:.4f}, W={item["W"]:.2f}) [{icon}]</span>'
                f"</div>"
            )
    else:
        ll_badges.append('<span class="muted">No paired (gauge, rate, span) prefix groups detected</span>')

    baseline_kpi = '<span class="muted">No baseline loaded</span>'
    if baseline is not None:
        b_cls = "pill-bad" if regress_cnt > 0 else "pill-good"
        baseline_kpi = (
            f'<span class="pill {b_cls}">{regress_cnt} regressions</span> '
            f'<span class="pill pill-good">{improved_cnt} improved</span>'
        )

    lat_rows_html = []
    for m in lat_metrics:
        base, tags = _split_labels(m["name"])
        is_child = "1" if tags else "0"
        tag_str = " ".join(tags)
        unmatched = int(m.get("unmatched", 0))
        aborted = int(m.get("aborted", 0))
        reorders = int(m.get("reorders", 0))
        unm_cls = ' class="bad-cell"' if unmatched > 0 else ""
        lat_rows_html.append(
            f'<tr class="lat-row" data-name="{_esc(m["name"].lower())}" '
            f'data-tags="{_esc(tag_str.lower())}" data-child="{is_child}">'
            f'<td class="mono name-cell">{_esc(base)}'
            + (f' <span class="tag-inline">{{{_esc(", ".join(tags))}}}</span>' if tags else "")
            + "</td>"
            f'<td><span class="kind-tag kind-{_esc(m["kind"])}">{_esc(m["kind"])}</span></td>'
            f'<td class="num">{_fmt_num(m.get("count", 0))}</td>'
            f'<td class="num">{_fmt_num(m.get("mean"))}</td>'
            f'<td class="num">{_fmt_num(m.get("p50"))}</td>'
            f'<td class="num">{_fmt_num(m.get("p90"))}</td>'
            f'<td class="num hi-col">{_fmt_num(m.get("p99"))}</td>'
            f'<td class="num">{_fmt_num(m.get("p999"))}</td>'
            f'<td class="num">{_fmt_num(m.get("max"))}</td>'
            f'<td class="num">{_fmt_num(m.get("outstanding_max")) if m["kind"] == "span" else "-"}</td>'
            f'<td class="num">{_fmt_num(reorders) if m["kind"] == "span" else "-"}</td>'
            f'<td class="num">{_fmt_num(aborted) if m["kind"] == "span" else "-"}</td>'
            f'<td class="num"{unm_cls}>{_fmt_num(unmatched) if m["kind"] == "span" else "-"}</td>'
            f"<td>{_render_delta_pills(delta_by_metric.get(m['name']))}</td>"
            f'<td class="chart-cell">{render_hist_cdf_svg(m)}</td>'
            f"</tr>"
        )

    rate_rows_html = []
    for m in rate_metrics:
        eff = m.get("efficiency")
        eff_str = f"{float(eff) * 100.0:.1f}%" if eff is not None else "-"
        cap_str = _fmt_num(m.get("capacity"), 3) if m.get("capacity") else "-"
        rate_rows_html.append(
            f"<tr>"
            f'<td class="mono name-cell">{_esc(m["name"])}</td>'
            f'<td class="num">{_fmt_num(m.get("total", 0))}</td>'
            f'<td class="num">{_fmt_num(m.get("per_tick"), 4)}</td>'
            f'<td class="num">{cap_str}</td>'
            f'<td class="num hi-col">{eff_str}</td>'
            f'<td class="num">{_fmt_num(m.get("peak"))}</td>'
            f'<td class="num">{_fmt_num(m.get("min"))}</td>'
            f"<td>{_render_delta_pills(delta_by_metric.get(m['name']))}</td>"
            f'<td class="chart-cell">{render_sparkline_svg(m)}</td>'
            f"</tr>"
        )

    bins_cards_html = []
    for m in bins_metrics:
        bins_cards_html.append(
            f'<div class="util-card">'
            f'<div class="util-hdr"><span class="mono">{_esc(m["name"])}</span>'
            f'<span class="muted">total: {_fmt_num(m.get("total", 0))} cycles</span></div>'
            f"{render_bins_svg(m)}"
            f"</div>"
        )

    gauge_rows_html = []
    for m in gauge_metrics:
        gauge_rows_html.append(
            f"<tr>"
            f'<td class="mono name-cell">{_esc(m["name"])}</td>'
            f'<td class="num">{_fmt_num(m.get("mean"))}</td>'
            f'<td class="num">{_fmt_num(m.get("p50"))}</td>'
            f'<td class="num">{_fmt_num(m.get("p90"))}</td>'
            f'<td class="num hi-col">{_fmt_num(m.get("p99"))}</td>'
            f'<td class="num">{_fmt_num(m.get("max"))}</td>'
            f'<td class="chart-cell">{render_gauge_svg(m)}</td>'
            f'<td class="chart-cell">{render_hist_cdf_svg(m, width=220, height=62)}</td>'
            f"</tr>"
        )

    scalar_rows_html = []
    for m in scalar_metrics:
        detail = (
            f'{_fmt_num(m.get("num", 0))} / {_fmt_num(m.get("den", 0))}'
            if m.get("kind") == "ratio"
            else "monotonic counter"
        )
        val = (
            f'{float(m.get("value", 0.0)) * 100.0:.2f}% ({_fmt_num(m.get("value"), 4)})'
            if m.get("kind") == "ratio"
            else _fmt_num(m.get("value", 0))
        )
        scalar_rows_html.append(
            f"<tr>"
            f'<td class="mono">{_esc(m["name"])}</td>'
            f'<td><span class="kind-tag kind-{_esc(m["kind"])}">{_esc(m["kind"])}</span></td>'
            f'<td class="num hi-col">{val}</td>'
            f'<td class="muted">{detail}</td>'
            f"</tr>"
        )

    region_rows_html = []
    for reg in regions:
        rname = reg.get("name", "")
        t0, t1 = int(reg.get("t0", 0)), int(reg.get("t1", 0))
        dur = t1 - t0
        for rm in reg.get("metrics", []):
            kind = rm.get("kind", "")
            primary = "-"
            secondary = "-"
            if kind in ("hist", "span", "gauge"):
                primary = f'mean {_fmt_num(rm.get("mean"))} (n={_fmt_num(rm.get("count", 0))})'
                secondary = (
                    f'p50={_fmt_num(rm.get("p50"))} p99={_fmt_num(rm.get("p99"))} max={_fmt_num(rm.get("max"))}'
                    if "p99" in rm
                    else f'max={_fmt_num(rm.get("max"))}'
                )
            elif kind == "rate":
                primary = f'{_fmt_num(rm.get("per_tick"), 4)}/tick (tot={_fmt_num(rm.get("total", 0))})'
                eff = rm.get("efficiency")
                secondary = f"eff={float(eff) * 100.0:.1f}%" if eff is not None else "-"
            elif kind == "bins":
                rb = rm.get("bins", {})
                tot = sum(rb.values()) or 1
                secondary = ", ".join(f"{k}:{v * 100.0 / tot:.1f}%" for k, v in list(rb.items())[:4])
                primary = f"{_fmt_num(rm.get('total', tot))} cycles"
            elif kind in ("counter", "ratio"):
                primary = _fmt_num(rm.get("value"), 4)
            region_rows_html.append(
                f"<tr>"
                f'<td class="mono"><strong>{_esc(rname)}</strong></td>'
                f'<td class="num">{t0:,} .. {t1:,} ({dur:,})</td>'
                f'<td class="mono">{_esc(rm.get("name", ""))}</td>'
                f'<td><span class="kind-tag kind-{_esc(kind)}">{_esc(kind)}</span></td>'
                f'<td class="hi-col">{primary}</td>'
                f'<td class="muted">{secondary}</td>'
                f"</tr>"
            )

    sla_cls = "kpi-ok" if sla_fails == 0 else "kpi-bad"

    return f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{_esc(title)}</title>
<style>
  :root {{
    --bg: #0b1120;
    --panel: #111827;
    --panel-alt: #1e293b;
    --border: #26334d;
    --text: #e2e8f0;
    --muted: #94a3b8;
    --accent: #38bdf8;
    --good: #10b981;
    --warn: #f59e0b;
    --bad: #ef4444;
  }}
  * {{ box-sizing: border-box; }}
  body {{
    margin: 0;
    padding: 20px 26px 48px;
    background: var(--bg);
    color: var(--text);
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    font-size: 13px;
    line-height: 1.45;
  }}
  header.top-bar {{
    display: flex;
    flex-wrap: wrap;
    justify-content: space-between;
    align-items: center;
    gap: 12px;
    padding-bottom: 16px;
    border-bottom: 1px solid var(--border);
    margin-bottom: 18px;
  }}
  h1 {{ margin: 0; font-size: 20px; font-weight: 700; letter-spacing: -0.01em; }}
  h2 {{ margin: 0; font-size: 15px; font-weight: 600; color: #f8fafc; }}
  .sub-meta {{ color: var(--muted); font-size: 12px; margin-top: 3px; }}
  .kpi-grid {{
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(220px, 1fr));
    gap: 12px;
    margin-bottom: 18px;
  }}
  .kpi-card {{
    background: var(--panel);
    border: 1px solid var(--border);
    border-radius: 8px;
    padding: 12px 14px;
  }}
  .kpi-card.kpi-ok {{ border-left: 4px solid var(--good); }}
  .kpi-card.kpi-bad {{ border-left: 4px solid var(--bad); }}
  .kpi-lbl {{ color: var(--muted); font-size: 11px; text-transform: uppercase; letter-spacing: 0.05em; }}
  .kpi-val {{ font-size: 18px; font-weight: 700; margin-top: 4px; }}
  .kpi-foot {{ font-size: 11px; color: var(--muted); margin-top: 4px; }}
  .panel {{
    background: var(--panel);
    border: 1px solid var(--border);
    border-radius: 8px;
    padding: 14px 16px;
    margin-bottom: 18px;
  }}
  .panel-hdr {{
    display: flex;
    flex-wrap: wrap;
    justify-content: space-between;
    align-items: center;
    gap: 10px;
    margin-bottom: 12px;
  }}
  .toolbar {{
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
    margin-bottom: 10px;
  }}
  input.filter-box {{
    background: #0f172a;
    color: var(--text);
    border: 1px solid var(--border);
    border-radius: 6px;
    padding: 6px 10px;
    min-width: 250px;
    font-size: 12px;
  }}
  .chip-btn {{
    background: var(--panel-alt);
    color: var(--text);
    border: 1px solid var(--border);
    border-radius: 999px;
    padding: 3px 9px;
    font-size: 11px;
    cursor: pointer;
  }}
  .chip-btn.active {{
    background: #0284c7;
    border-color: #38bdf8;
    color: #fff;
  }}
  .table-wrap {{ overflow-x: auto; }}
  table {{
    width: 100%;
    border-collapse: collapse;
    font-size: 12px;
  }}
  th, td {{
    padding: 7px 8px;
    border-bottom: 1px solid #1e293b;
    vertical-align: middle;
    text-align: left;
  }}
  th {{
    color: var(--muted);
    font-weight: 600;
    font-size: 11px;
    text-transform: uppercase;
    letter-spacing: 0.03em;
    background: #0f172a;
    position: sticky;
    top: 0;
    cursor: pointer;
    user-select: none;
  }}
  tr:hover td {{ background: rgba(56, 189, 248, 0.04); }}
  td.num, th.num {{ text-align: right; font-variant-numeric: tabular-nums; }}
  td.hi-col {{ color: #f8fafc; font-weight: 600; }}
  td.bad-cell {{ color: var(--bad); font-weight: 700; }}
  .mono {{ font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace; }}
  .muted {{ color: var(--muted); }}
  .tag-inline {{ color: var(--accent); font-size: 11px; }}
  .kind-tag {{
    display: inline-block;
    padding: 1px 6px;
    border-radius: 4px;
    font-size: 10px;
    font-weight: 600;
    text-transform: uppercase;
    background: var(--panel-alt);
  }}
  .kind-span {{ color: #38bdf8; }}
  .kind-hist {{ color: #a78bfa; }}
  .kind-rate {{ color: #34d399; }}
  .kind-gauge {{ color: #c084fc; }}
  .kind-bins {{ color: #fbbf24; }}
  .kind-counter, .kind-ratio {{ color: #94a3b8; }}
  .pill, .badge {{
    display: inline-block;
    padding: 2px 7px;
    border-radius: 999px;
    font-size: 11px;
    font-weight: 600;
  }}
  .badge-info {{ background: #1e293b; color: var(--accent); border: 1px solid #0369a1; }}
  .pill-good {{ background: rgba(16, 185, 129, 0.16); color: #34d399; border: 1px solid rgba(16, 185, 129, 0.4); }}
  .pill-bad {{ background: rgba(239, 68, 68, 0.16); color: #f87171; border: 1px solid rgba(239, 68, 68, 0.45); }}
  .pill-warn {{ background: rgba(245, 158, 11, 0.16); color: #fbbf24; border: 1px solid rgba(245, 158, 11, 0.45); }}
  .pill-neutral {{ background: #1e293b; color: var(--muted); }}
  .ll-row {{ display: flex; flex-wrap: wrap; gap: 8px; margin-top: 6px; }}
  .ll-badge {{ padding: 5px 10px; border-radius: 6px; font-size: 12px; }}
  .ll-sub {{ font-size: 11px; opacity: 0.9; margin-left: 4px; }}
  .chart-svg {{ display: block; background: #0b1324; border-radius: 4px; border: 1px solid #1e293b; }}
  .svg-lbl {{ fill: #94a3b8; font-size: 9px; font-family: ui-monospace, monospace; }}
  .util-card {{
    background: #0f172a;
    border: 1px solid #1e293b;
    border-radius: 6px;
    padding: 10px 12px;
    margin-bottom: 10px;
  }}
  .util-hdr {{ display: flex; justify-content: space-between; margin-bottom: 6px; font-size: 12px; }}
  .legend-row {{ display: flex; flex-wrap: wrap; gap: 12px; margin-top: 6px; font-size: 11px; }}
  .legend-chip i {{
    display: inline-block;
    width: 9px;
    height: 9px;
    border-radius: 2px;
    margin-right: 5px;
    vertical-align: middle;
  }}
</style>
</head>
<body>
  <header class="top-bar">
    <div>
      <h1>{_esc(title)}</h1>
      <div class="sub-meta">Schema: <span class="mono">{_esc(schema)}</span> &bull; ROI Window: <span class="mono">{_esc(roi_str)}</span></div>
    </div>
    <div>
      <span class="badge badge-info">{len(all_metrics)} metrics ({labelled_cnt} tagged)</span>
      <span class="badge badge-info">{len(regions)} regions</span>
    </div>
  </header>

  <section class="kpi-grid">
    <div class="kpi-card">
      <div class="kpi-lbl">ROI Window</div>
      <div class="kpi-val mono">{_esc(roi_str)}</div>
      <div class="kpi-foot">{len(lat_metrics)} latency / {len(rate_metrics)} bandwidth / {len(gauge_metrics)} gauges</div>
    </div>
    <div class="kpi-card {sla_cls}">
      <div class="kpi-lbl">SLA &amp; Protocol Health</div>
      <div class="kpi-val">{sla_pass} / {sla_checks} Passed</div>
      <div class="kpi-foot">{unmatched_spans} unmatched span metrics &bull; {ll_warns} Little's Law warnings</div>
    </div>
    <div class="kpi-card">
      <div class="kpi-lbl">Baseline Delta</div>
      <div class="kpi-val">{baseline_kpi}</div>
      <div class="kpi-foot">Threshold: &gt;2.0% shift on gating stats</div>
    </div>
  </section>

  <section class="panel" id="panel-littles-law">
    <div class="panel-hdr">
      <h2>Little's Law Queueing Health (L = &lambda; &middot; W)</h2>
      <span class="muted">Checks L / (&lambda;&middot;W) within 0.95..1.05 when unmatched == 0</span>
    </div>
    <div class="ll-row">{"".join(ll_badges)}</div>
  </section>

  <section class="panel" id="panel-latency">
    <div class="panel-hdr">
      <h2>Latency &amp; Percentile Distributions ({len(lat_metrics)})</h2>
      <span class="muted" id="lat-visible-cnt">Showing {len(lat_metrics)} of {len(lat_metrics)}</span>
    </div>
    <div class="toolbar">
      <input type="search" id="lat-search" class="filter-box" placeholder="Filter by metric name or {{k=v}} tag..." oninput="applyLatFilter()">
      <label class="muted"><input type="checkbox" id="hide-children" onchange="applyLatFilter()"> Hide {{k=v}} children</label>
      {tag_buttons}
    </div>
    <div class="table-wrap">
      <table id="lat-table">
        <thead>
          <tr>
            <th onclick="sortTable('lat-table', 0, false)">Metric</th>
            <th onclick="sortTable('lat-table', 1, false)">Kind</th>
            <th class="num" onclick="sortTable('lat-table', 2, true)">Count</th>
            <th class="num" onclick="sortTable('lat-table', 3, true)">Mean</th>
            <th class="num" onclick="sortTable('lat-table', 4, true)">p50</th>
            <th class="num" onclick="sortTable('lat-table', 5, true)">p90</th>
            <th class="num" onclick="sortTable('lat-table', 6, true)">p99</th>
            <th class="num" onclick="sortTable('lat-table', 7, true)">p99.9</th>
            <th class="num" onclick="sortTable('lat-table', 8, true)">Max</th>
            <th class="num" onclick="sortTable('lat-table', 9, true)">OutMax</th>
            <th class="num" onclick="sortTable('lat-table', 10, true)">Reorders</th>
            <th class="num" onclick="sortTable('lat-table', 11, true)">Aborted</th>
            <th class="num" onclick="sortTable('lat-table', 12, true)">Unmatched</th>
            <th>Baseline &Delta;</th>
            <th>Log2 Buckets &amp; CDF</th>
          </tr>
        </thead>
        <tbody>
          {"".join(lat_rows_html) if lat_rows_html else '<tr><td colspan="15" class="muted">No latency/histogram metrics recorded</td></tr>'}
        </tbody>
      </table>
    </div>
  </section>

  <section class="panel" id="panel-bandwidth">
    <div class="panel-hdr">
      <h2>Bandwidth &amp; Time-Series Windows ({len(rate_metrics)})</h2>
      <span class="muted">Windowed throughput, efficiency vs capacity, and series sparklines</span>
    </div>
    <div class="table-wrap">
      <table id="rate-table">
        <thead>
          <tr>
            <th onclick="sortTable('rate-table', 0, false)">Metric</th>
            <th class="num" onclick="sortTable('rate-table', 1, true)">Total</th>
            <th class="num" onclick="sortTable('rate-table', 2, true)">Per Tick</th>
            <th class="num" onclick="sortTable('rate-table', 3, true)">Capacity</th>
            <th class="num" onclick="sortTable('rate-table', 4, true)">Efficiency</th>
            <th class="num" onclick="sortTable('rate-table', 5, true)">Window Peak</th>
            <th class="num" onclick="sortTable('rate-table', 6, true)">Window Min</th>
            <th>Baseline &Delta;</th>
            <th>Time-Series Sparkline</th>
          </tr>
        </thead>
        <tbody>
          {"".join(rate_rows_html) if rate_rows_html else '<tr><td colspan="9" class="muted">No rate metrics recorded</td></tr>'}
        </tbody>
      </table>
    </div>
  </section>

  <section class="panel" id="panel-utilization">
    <div class="panel-hdr">
      <h2>Cycle Attribution &amp; Resource Utilization</h2>
      <span class="muted">{len(bins_metrics)} cycle breakdown bars &bull; {len(gauge_metrics)} occupancy gauges</span>
    </div>
    {"".join(bins_cards_html) if bins_cards_html else '<div class="muted" style="margin-bottom:10px">No cycle attribution (bins) metrics recorded</div>'}
    <div class="table-wrap">
      <table id="gauge-table">
        <thead>
          <tr>
            <th>Gauge Metric</th>
            <th class="num">Time-Weighted Mean</th>
            <th class="num">p50</th>
            <th class="num">p90</th>
            <th class="num">p99</th>
            <th class="num">Peak Depth</th>
            <th>Mean / p99 / Peak Occupancy</th>
            <th>Depth Histogram &amp; CDF</th>
          </tr>
        </thead>
        <tbody>
          {"".join(gauge_rows_html) if gauge_rows_html else '<tr><td colspan="8" class="muted">No gauge metrics recorded</td></tr>'}
        </tbody>
      </table>
    </div>
  </section>

  {f'''<section class="panel" id="panel-scalars">
    <div class="panel-hdr"><h2>Counters &amp; Ratios ({len(scalar_metrics)})</h2></div>
    <div class="table-wrap">
      <table>
        <thead><tr><th>Metric</th><th>Kind</th><th class="num">Value</th><th>Detail</th></tr></thead>
        <tbody>{"".join(scalar_rows_html)}</tbody>
      </table>
    </div>
  </section>''' if scalar_rows_html else ''}

  <section class="panel" id="panel-regions">
    <div class="panel-hdr">
      <h2>Regions Comparison ({len(regions)})</h2>
      <span class="muted">Phase / ROI window breakdown</span>
    </div>
    <div class="table-wrap">
      <table id="region-table">
        <thead>
          <tr>
            <th>Region</th>
            <th class="num">Window (t0 .. t1)</th>
            <th>Metric</th>
            <th>Kind</th>
            <th>Primary Stat</th>
            <th>Distribution / Detail</th>
          </tr>
        </thead>
        <tbody>
          {"".join(region_rows_html) if region_rows_html else '<tr><td colspan="6" class="muted">No regions recorded in this report</td></tr>'}
        </tbody>
      </table>
    </div>
  </section>

  {_render_trace_panel(trace_events)}

<script>
let activeTag = "";
function filterByTag(btn) {{
  const t = (btn.getAttribute("data-tag") || "").toLowerCase();
  if (activeTag === t) {{
    activeTag = "";
    btn.classList.remove("active");
  }} else {{
    document.querySelectorAll(".chip-btn").forEach(b => b.classList.remove("active"));
    activeTag = t;
    btn.classList.add("active");
  }}
  applyLatFilter();
}}

function applyLatFilter() {{
  const q = (document.getElementById("lat-search").value || "").toLowerCase().trim();
  const hideKids = document.getElementById("hide-children").checked;
  const rows = document.querySelectorAll("#lat-table tbody tr.lat-row");
  let shown = 0;
  rows.forEach(r => {{
    const nm = r.getAttribute("data-name") || "";
    const tg = r.getAttribute("data-tags") || "";
    const isChild = r.getAttribute("data-child") === "1";
    let ok = true;
    if (hideKids && isChild) ok = false;
    if (ok && q && !nm.includes(q) && !tg.includes(q)) ok = false;
    if (ok && activeTag && !tg.split(" ").includes(activeTag)) ok = false;
    r.style.display = ok ? "" : "none";
    if (ok) shown++;
  }});
  const lbl = document.getElementById("lat-visible-cnt");
  if (lbl) lbl.textContent = "Showing " + shown + " of " + rows.length;
}}

const sortState = {{}};
function sortTable(tableId, colIdx, numeric) {{
  const tbl = document.getElementById(tableId);
  if (!tbl || !tbl.tBodies[0]) return;
  const tbody = tbl.tBodies[0];
  const rows = Array.from(tbody.rows).filter(r => r.cells.length > colIdx);
  const key = tableId + ":" + colIdx;
  const asc = !sortState[key];
  sortState[key] = asc;
  rows.sort((a, b) => {{
    const ta = (a.cells[colIdx].textContent || "").replace(/[,%]/g, "").trim();
    const tb = (b.cells[colIdx].textContent || "").replace(/[,%]/g, "").trim();
    if (numeric) {{
      const na = parseFloat(ta);
      const nb = parseFloat(tb);
      const va = isNaN(na) ? -1e30 : na;
      const vb = isNaN(nb) ? -1e30 : nb;
      return asc ? va - vb : vb - va;
    }}
    return asc ? ta.localeCompare(tb) : tb.localeCompare(ta);
  }});
  rows.forEach(r => tbody.appendChild(r));
}}
</script>
</body>
</html>
"""


def build_dashboard(input_path, output_path="perf_dashboard.html", baseline_path=None, trace_path=None, title=None):
    """Load input JSON files and write the standalone HTML5 dashboard to output_path."""
    rep = perf_diff.load(input_path)
    base_rep = perf_diff.load(baseline_path) if baseline_path else None
    trace_ev = perf_diff.load(trace_path) if trace_path else None
    page_title = title or f"std_perf Dashboard ({os.path.basename(input_path)})"
    doc = generate_html(rep, baseline=base_rep, trace_events=trace_ev, title=page_title)
    out_dir = os.path.dirname(os.path.abspath(output_path))
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)
    with open(output_path, "w", encoding="utf-8") as f:
        f.write(doc)
    return output_path


def main(argv=None):
    """CLI entry point for std_perf_html.py."""
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("input", metavar="INPUT.json", help="Input std_perf/1 (or dv_perf/1) JSON report")
    ap.add_argument("-o", "--output", default="perf_dashboard.html", help="Output HTML path (default: perf_dashboard.html)")
    ap.add_argument("--baseline", default=None, help="Optional baseline JSON report for delta pills")
    ap.add_argument("--trace", default=None, help="Optional Chrome trace JSON file for waterfall summary")
    ap.add_argument("--title", default=None, help="Dashboard page title")
    args = ap.parse_args(argv)
    out = build_dashboard(
        args.input,
        output_path=args.output,
        baseline_path=args.baseline,
        trace_path=args.trace,
        title=args.title,
    )
    print(f"wrote dashboard -> {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
