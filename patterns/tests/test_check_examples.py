import os, shutil, subprocess, pathlib

ROOT = pathlib.Path(__file__).resolve().parents[1]
GOOD = '`include "uvm_macros.svh"\nimport uvm_pkg::*;\nclass c extends uvm_object;\n  function new(string name=""); super.new(name); endfunction\nendclass\n'
BAD = "class c extends uvm_object\n  this is not systemverilog\n"

def make_examples(tmp_path, before, after):
    ex = tmp_path / "examples"
    shutil.copytree(ROOT / "examples" / "uvm_stub", ex / "uvm_stub")
    d = ex / "sample"; d.mkdir()
    (d / "before.sv").write_text(before); (d / "after.sv").write_text(after)
    return ex

def run(ex, tmp_path):
    return subprocess.run(["sh", str(ROOT / "scripts/check_examples.sh"), str(ex)],
                          capture_output=True, text=True, cwd=tmp_path)

def test_good_examples_pass(tmp_path):
    r = run(make_examples(tmp_path, GOOD, GOOD), tmp_path)
    assert r.returncode == 0, r.stdout + r.stderr
    assert "PARSE_OK 2 files" in r.stdout
    assert (tmp_path / "build/verilator.log").exists()

def test_bad_example_fails(tmp_path):
    r = run(make_examples(tmp_path, GOOD, BAD), tmp_path)
    assert r.returncode == 1
    assert "after.sv" in r.stdout + r.stderr

def test_empty_directory_fails(tmp_path):
    ex = tmp_path / "examples"
    shutil.copytree(ROOT / "examples" / "uvm_stub", ex / "uvm_stub")
    r = run(ex, tmp_path)
    assert r.returncode == 1, r.stdout + r.stderr
    assert "no example files" in r.stdout + r.stderr
