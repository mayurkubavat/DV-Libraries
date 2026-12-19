#!/usr/bin/env python3
"""Run a Verilator command and an SV++ (svpp) command in parallel and compare outcomes.

Usage:
  python3 tools/dual_sim_run.py \\
    --name std_rv \\
    --verilator-cmd "make -C libraries/std_rv test" \\
    --svpp-cmd "svpp --top tb_top -I ... ..." \\
    [--json build/dual_sim_report.json]
"""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import pathlib
import re
import subprocess
import sys
import time

UVM_PASS_RE = re.compile(r"UVM TEST PASSED|VEC .+ PASSED")
UVM_ERR_RE = re.compile(r"UVM_ERROR\s*:\s*(\d+)")
UVM_FATAL_RE = re.compile(r"UVM_FATAL\s*:\s*(\d+)")


def run_one(sim: str, cmd: str, cwd: pathlib.Path, timeout_s: int) -> dict:
    t0 = time.monotonic()
    try:
        proc = subprocess.run(
            cmd,
            shell=True,
            cwd=str(cwd),
            capture_output=True,
            text=True,
            timeout=timeout_s,
        )
        elapsed = round(time.monotonic() - t0, 3)
        combined = (proc.stdout or "") + (proc.stderr or "")
        err_m = UVM_ERR_RE.findall(combined)
        fatal_m = UVM_FATAL_RE.findall(combined)
        uvm_errors = int(err_m[-1]) if err_m else None
        uvm_fatals = int(fatal_m[-1]) if fatal_m else None
        passed_marker = bool(UVM_PASS_RE.search(combined))
        ok = (
            proc.returncode == 0
            and (uvm_errors in (None, 0))
            and (uvm_fatals in (None, 0))
        )
        return {
            "simulator": sim,
            "cmd": cmd,
            "returncode": proc.returncode,
            "ok": ok,
            "passed_marker": passed_marker,
            "uvm_errors": uvm_errors,
            "uvm_fatals": uvm_fatals,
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
            "uvm_errors": None,
            "uvm_fatals": None,
            "elapsed_s": round(time.monotonic() - t0, 3),
            "tail": [f"TIMEOUT after {timeout_s}s: {exc}"],
        }


def classify(vlt: dict, svpp: dict) -> str:
    if vlt["ok"] and svpp["ok"]:
        if vlt["passed_marker"] == svpp["passed_marker"]:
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
    args = ap.parse_args()

    cwd = pathlib.Path(args.cwd).resolve()
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        f_vlt = pool.submit(run_one, "verilator", args.verilator_cmd, cwd, args.timeout)
        f_svpp = pool.submit(run_one, "svpp", args.svpp_cmd, cwd, args.timeout)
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
            for line in res["tail"][-15:]:
                print(" ", line)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
