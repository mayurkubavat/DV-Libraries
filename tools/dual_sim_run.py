#!/usr/bin/env python3
"""Run a Verilator command and an SV++ (svpp) command in parallel and compare outcomes.

Usage:
  python3 tools/dual_sim_run.py \\
    --name std_rv \\
    --verilator-cmd "make -C libraries/std_rv test" \\
    --svpp-cmd "svpp --top tb_top -I ... ..." \\
    [--json build/dual_sim_report.json] [--expected-events oracle.json]

Run one test per invocation. Valid terminals include VEC <file> PASSED
(<n> checks), UVM TEST PASSED with both severity counts, OBS done <id>
following observations, and n/n checks passed. For a strict gate supply
a nonempty JSON array of exact expected records under --expected-events.
Use ordered OBS records for arbitrary payloads. UVM_INFO records are
normalized to [id] message. The JSON report exposes the compared events.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import pathlib
import re
import signal
import subprocess
import sys
import time

# Machine-readable records. Keep IDs, order, multiplicity and payload. Build
# paths and simulator banners have no bearing on the expected behavior.
VEC = re.compile(r"VEC (.+) PASSED \((\d+) checks?\)")
COUNTS = re.compile(r"(\d+)/(\d+) checks passed")
UVM_INFO = re.compile(r"UVM_INFO\s+.*?\[([^\]]+)\]\s+(.+)")
SEVERITY = re.compile(r"UVM_(ERROR|FATAL)\s*:\s*(\d+)")
FAILURE = re.compile(
    r"^(?:%?(?:error|fatal|fail(?:ed|ure)?|timeout|time limit reached)\b|"
    r"UVM_(?:ERROR|FATAL)\b|(?:UVM )?TEST FAILED\b|VEC .+ FAILED\b|"
    r"sv\+\+: (?:fail|incomplete)\b|.*\$fatal\b|\[E_[A-Z0-9_]+\])", re.IGNORECASE
)


def grade(log: str, expected: list[str] | None = None) -> dict:
    """An empty or truncated transcript cannot establish equivalence."""
    events: list[str] = []
    issues: list[str] = []
    errors: list[int] = []
    fatals: list[int] = []
    vectors: set[str] = set()
    uvm_passes = 0
    obs_done = 0
    summaries = 0
    observations = 0
    for raw in log.splitlines():
        line = raw.strip()
        sev = SEVERITY.fullmatch(line)
        if sev:
            (errors if sev[1] == "ERROR" else fatals).append(int(sev[2]))
            continue
        info = UVM_INFO.fullmatch(line)
        if info:
            tag, message = info.groups()
            if FAILURE.match(message):
                issues.append(line)
            if tag in {"RNTST", "UVM/RELNOTES", "TEST_DONE", "UVM/REPORT/SERVER"}:
                continue
            if message == "UVM TEST PASSED":
                uvm_passes += 1
            events.append(f"[{tag}] {message}")
            continue
        if FAILURE.match(line):
            issues.append(line)
        elif line == "UVM TEST PASSED":
            uvm_passes += 1
            events.append(line)
        elif match := VEC.fullmatch(line):
            if match[1] in vectors or int(match[2]) == 0:
                issues.append(f"duplicate or empty vector: {line}")
            vectors.add(match[1])
            events.append(line)
        elif match := COUNTS.fullmatch(line):
            if int(match[1]) != int(match[2]) or int(match[2]) == 0:
                issues.append(line)
            summaries += 1
            events.append(line)
        elif line.startswith("OBS done "):
            obs_done += 1
            events.append(line)
        elif re.match(r"(?:OBS |CHECK |RESULT\b|result=|TEST |MUTANT |ORACLE:)", line):
            if obs_done:
                issues.append("observation after OBS done")
            observations += 1
            events.append(line)

    if uvm_passes or errors or fatals:
        if uvm_passes != 1 or errors != [0] or fatals != [0]:
            issues.append("expected one UVM pass and one clean ERROR/FATAL summary")
    if obs_done and (obs_done != 1 or observations == 0):
        issues.append("missing observations or duplicate OBS done")
    if summaries > 1:
        issues.append("multiple check summaries")
    marker = bool(vectors or uvm_passes or obs_done or summaries)
    if not marker:
        issues.append("no terminal check record")
    if expected is not None and expected != events:
        issues.append("event sequence differs from expected events")
    return {
        "passed_marker": marker,
        "events": events,
        "issues": issues,
        "uvm_errors": sum(errors) if errors else None,
        "uvm_fatals": sum(fatals) if fatals else None,
    }


def run_one(sim: str, cmd: str, cwd: pathlib.Path, timeout_s: int, expected: list[str] | None = None) -> dict:
    t0 = time.monotonic()
    try:
        # The shell can launch child simulators. Bound the entire process
        # group so a timed-out comparison cannot keep writing old results.
        with subprocess.Popen(cmd, shell=True, cwd=str(cwd), start_new_session=True,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) as proc:
            try:
                stdout, stderr = proc.communicate(timeout=timeout_s)
            except subprocess.TimeoutExpired:
                try:
                    os.killpg(proc.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                proc.communicate()
                raise
        elapsed = round(time.monotonic() - t0, 3)
        combined = (stdout or "") + "\n" + (stderr or "")
        evidence = grade(combined, expected)
        return {
            "simulator": sim,
            "cmd": cmd,
            "returncode": proc.returncode,
            "ok": proc.returncode == 0 and not evidence["issues"],
            **evidence,
            "elapsed_s": elapsed,
            "tail": combined.splitlines()[-40:],
        }
    except subprocess.TimeoutExpired as exc:
        return {
            "simulator": sim,
            "cmd": cmd,
            "returncode": -1,
            "ok": False,
            "passed_marker": False,
            "events": [],
            "issues": ["simulator timed out"],
            "uvm_errors": None,
            "uvm_fatals": None,
            "elapsed_s": round(time.monotonic() - t0, 3),
            "tail": [f"TIMEOUT after {timeout_s}s: {exc}"],
        }


def classify(vlt: dict, svpp: dict) -> str:
    if vlt["ok"] and svpp["ok"]:
        if vlt["events"] == svpp["events"]:
            return "MATCH_PASS"
        return "DIVERGENCE_OUTPUT_MISMATCH"
    if vlt["ok"] and not svpp["ok"]:
        return "DIVERGENCE_SVPP_ONLY"
    if not vlt["ok"] and svpp["ok"]:
        return "DIVERGENCE_VERILATOR_ONLY"
    return "MATCH_FAIL_OR_BOTH_FAILED"


def main() -> int:
    ap = argparse.ArgumentParser(description="Run Verilator and SV++ in parallel and compare outputs.")
    ap.add_argument("--name", required=True, help="Suite or test name")
    ap.add_argument("--verilator-cmd", required=True, help="Shell command for Verilator run")
    ap.add_argument("--svpp-cmd", required=True, help="Shell command for SV++ (svpp) run")
    ap.add_argument("--cwd", default=".", help="Working directory")
    ap.add_argument("--timeout", type=int, default=300, help="Per-simulator timeout in seconds")
    ap.add_argument("--json", dest="json_out", default="", help="Optional JSON report path")
    ap.add_argument("--expected-events", type=pathlib.Path, help="JSON list of exact expected records")
    args = ap.parse_args()
    expected = None
    if args.expected_events:
        try:
            expected = json.loads(args.expected_events.read_text(encoding="utf-8"))
        except (OSError, ValueError) as exc:
            ap.error(str(exc))
        if not isinstance(expected, list) or not expected or not all(isinstance(s, str) and s for s in expected):
            ap.error("--expected-events requires a nonempty JSON list of nonempty strings")

    cwd = pathlib.Path(args.cwd).resolve()
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        f_vlt = pool.submit(run_one, "verilator", args.verilator_cmd, cwd, args.timeout, expected)
        f_svpp = pool.submit(run_one, "svpp", args.svpp_cmd, cwd, args.timeout, expected)
        vlt = f_vlt.result()
        svpp = f_svpp.result()

    verdict = classify(vlt, svpp)
    report = {
        "name": args.name,
        "verdict": verdict,
        "verilator": vlt,
        "svpp": svpp,
    }
    if args.json_out:
        out_p = pathlib.Path(args.json_out)
        out_p.parent.mkdir(parents=True, exist_ok=True)
        out_p.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")

    print(
        f"[DUAL-SIM] {args.name}: {verdict} "
        f"(verilator rc={vlt['returncode']} {vlt['elapsed_s']}s | "
        f"svpp rc={svpp['returncode']} {svpp['elapsed_s']}s)"
    )
    if verdict != "MATCH_PASS":
        for res in (vlt, svpp):
            print(f"--- {res['simulator']} tail (rc={res['returncode']}) ---")
            for issue in res.get("issues", []):
                print(" ", issue)
            for line in res["tail"][-15:]:
                print(" ", line)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
