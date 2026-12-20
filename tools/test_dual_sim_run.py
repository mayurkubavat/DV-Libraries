"""Adversarial checks for the two-command simulation gate."""

import json
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile
import unittest

import dual_sim_run as gate


SUMMARY = "UVM_ERROR :    0\nUVM_FATAL :    0"
UVM = "UVM_INFO bench.sv(12) @ 9: uvm_test_top [FIFO_TEST] UVM TEST PASSED\n" + SUMMARY
VEC = "VEC fifo.vec PASSED (17 checks)"


def command(log):
    return "printf '%s\\n' " + shlex.quote(log)


def classify(lhs, rhs):
    a = gate.run_one("verilator", command(lhs), Path.cwd(), 10)
    b = gate.run_one("svpp", command(rhs), Path.cwd(), 10)
    return gate.classify(a, b)


class DualSimTests(unittest.TestCase):
    def test_matching_witnesses(self):
        for log in (VEC, UVM, "OBS count 12\nOBS done fifo", "13/13 checks passed"):
            with self.subTest(log=log):
                self.assertEqual(classify(log, log), "MATCH_PASS")

    def test_different_build_paths(self):
        self.assertEqual(classify(UVM, UVM.replace("bench.sv(12)", "sub/bench.sv(23)")), "MATCH_PASS")

    def test_false_green(self):
        for log in ("", "UVM TEST PASSED", "echo " + VEC, VEC + "\nFAIL count", VEC + "\nUVM_INFO t.sv(1) [TEST_DONE] FAIL", "OBS start",
                    "OBS done fifo", VEC + "\n" + VEC, UVM + "\n" + SUMMARY,
                    "VEC fifo.vec PASSED (0 checks)", "UVM_ERROR @ 5: bad\n" + UVM,
                    "UVM_FATAL : 1\n" + UVM, "11/12 checks passed", UVM + "\n%Error: finish",
                    VEC + "\nVEC next.vec FAILED (1 of 2 checks)", "UVM TEST FAILED\n" + UVM,
                    UVM.replace("UVM_FATAL :    0", ""), VEC + "\nTIMEOUT",
                    VEC + "\nsv++: incomplete: time limit", VEC + "\nsv++: fail: assertion",
                    "VEC sample PASSED", VEC + "\n%Warning: partial read\n[E_MALFORMED_3]"):
            with self.subTest(log=log):
                self.assertNotEqual(classify(log, log), "MATCH_PASS")

    def test_payload_and_order_divergence(self):
        for lhs, rhs in ((VEC, VEC.replace("fifo", "other")), (VEC, VEC.replace("17", "27")),
                         ("result=5\n" + UVM, "result=9\n" + UVM),
                         (UVM, UVM.replace("FIFO_TEST", "OTHER_TEST")),
                         ("OBS a\nOBS b\n" + VEC, "OBS b\nOBS a\n" + VEC),
                         ("OBS a\n" + VEC, "OBS a\nOBS a\n" + VEC),
                         ("UVM_INFO @ 9: tb [FIFO_SUMMARY] result=4\n" + UVM,
                          "UVM_INFO @ 9: tb [FIFO_SUMMARY] result=5\n" + UVM)):
            with self.subTest(lhs=lhs, rhs=rhs):
                self.assertEqual(classify(lhs, rhs), "DIVERGENCE_OUTPUT_MISMATCH")

    def test_timeout_discards_partial_pass(self):
        partial = command(VEC) + "; sleep 5"
        result = gate.run_one("svpp", partial, Path.cwd(), 0.1)
        self.assertFalse(result["ok"])
        self.assertEqual(result["events"], [])
        self.assertEqual(result["issues"], ["simulator timed out"])

    def test_nonzero_exit_and_stderr(self):
        for cmd in (command(VEC) + "; exit 2", command(VEC) + "; echo FAIL >&2"):
            self.assertFalse(gate.run_one("svpp", cmd, Path.cwd(), 10)["ok"])

    def test_cli_rejects_matching_but_incomplete(self):
        with tempfile.TemporaryDirectory() as temp:
            expected = Path(temp) / "expected.json"
            expected.write_text(json.dumps(["OBS a", "OBS b", VEC]))
            report = Path(temp) / "report.json"
            for log, code in (("OBS a\n" + VEC, 1), ("OBS a\nOBS b\n" + VEC, 0)):
                p = subprocess.run([sys.executable, gate.__file__, "--name", "negative",
                                    "--verilator-cmd", command(log), "--svpp-cmd", command(log),
                                    "--expected-events", str(expected), "--json", str(report)],
                                   capture_output=True, text=True, timeout=10)
                self.assertEqual(p.returncode, code, p.stderr)
                self.assertEqual(json.loads(report.read_text())["verdict"] == "MATCH_PASS", code == 0)


if __name__ == "__main__":
    unittest.main()
