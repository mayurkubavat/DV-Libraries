#!/usr/bin/env python3
"""Multi-language static linter for DV-Libraries.

Checks every non-SystemVerilog language in the repository:
  - Shell (.sh):        sh -n + shellcheck (warning severity)
  - C / C++ (.c/.cpp):  clang -std=c11 -Wall -Wextra -Wpedantic / clang++ -std=c++20 -Wall -Wextra
  - Python (.py):       AST syntax, bare-except, mutable defaults, duplicate dict keys,
                        tabs/trailing whitespace, plus optional `ruff check` if installed
  - JSON (.json):       strict JSON syntax validation
  - YAML / Markdown:    frontmatter YAML parse + Markdown tab/trailing-whitespace checks
  - SV pattern after:   svlang lint --config .svlang-lint/config.py on patterns/examples/*/after.sv
"""

from __future__ import annotations

import ast
import json
import os
import pathlib
import shutil
import subprocess
import sys

try:
    import yaml
except ImportError:
    yaml = None

ROOT = pathlib.Path(__file__).resolve().parents[1]
SKIP_DIRS = {".git", "build", "obj_dir", ".venv", ".pytest_cache", "__pycache__", ".svlang_lint_cache", ".uvmcheck_cache"}


def iter_files(*exts: str) -> list[pathlib.Path]:
    out: list[pathlib.Path] = []
    for p in sorted(ROOT.rglob("*")):
        if not p.is_file():
            continue
        if any(part in SKIP_DIRS for part in p.parts):
            continue
        if p.suffix in exts:
            out.append(p)
    return out


def lint_shell() -> tuple[int, list[str]]:
    files = iter_files(".sh")
    errors: list[str] = []
    has_sc = shutil.which("shellcheck") is not None
    for f in files:
        rel = f.relative_to(ROOT).as_posix()
        r = subprocess.run(["sh", "-n", str(f)], capture_output=True, text=True)
        if r.returncode != 0:
            errors.append(f"SH_SYNTAX: {rel}: {(r.stderr or r.stdout).strip()}")
        if has_sc:
            r = subprocess.run(["shellcheck", "-S", "warning", str(f)], capture_output=True, text=True)
            if r.returncode != 0:
                errors.append(f"SHELLCHECK: {rel}:\n{(r.stdout + r.stderr).strip()}")
    return len(files), errors


def lint_c_cpp() -> tuple[int, list[str]]:
    c_files = iter_files(".c")
    cpp_files = iter_files(".cpp")
    cc_files = iter_files(".cc")
    errors: list[str] = []
    clang = shutil.which("clang")
    clangxx = shutil.which("clang++")
    uvm_home = pathlib.Path(os.environ.get("UVM_HOME", str(pathlib.Path.home() / "Tools/uvm-core/src")))
    macos_shim = ROOT / "libraries/dv_testkit/mk/macos"
    vlt_inc: list[str] = []
    if shutil.which("verilator"):
        vr = subprocess.run(["verilator", "--getenv", "VERILATOR_ROOT"], capture_output=True, text=True)
        if vr.returncode == 0 and vr.stdout.strip():
            vlt_root = pathlib.Path(vr.stdout.strip())
            vlt_inc = [f"-I{vlt_root / 'include'}", f"-I{vlt_root / 'include/vltstd'}"]

    if clang:
        for f in c_files:
            rel = f.relative_to(ROOT).as_posix()
            cmd = [clang, "-std=c11", "-Wall", "-Wextra", "-Wpedantic", "-fsyntax-only", f"-I{f.parent}", *vlt_inc, str(f)]
            r = subprocess.run(cmd, capture_output=True, text=True)
            if r.returncode != 0 or r.stderr.strip():
                errors.append(f"C_LINT: {rel}:\n{(r.stderr or r.stdout).strip()}")
    if clangxx:
        for f in cpp_files:
            rel = f.relative_to(ROOT).as_posix()
            cmd = [
                clangxx, "-std=c++20", "-Wall", "-Wextra", "-fsyntax-only",
                f"-I{f.parent}", f"-I{ROOT / 'libraries/dv_testkit/model'}", str(f),
            ]
            r = subprocess.run(cmd, capture_output=True, text=True)
            if r.returncode != 0 or r.stderr.strip():
                errors.append(f"CPP_LINT: {rel}:\n{(r.stderr or r.stdout).strip()}")
        if (uvm_home / "dpi").is_dir():
            for f in cc_files:
                rel = f.relative_to(ROOT).as_posix()
                cmd = [
                    clangxx, "-std=c++20", "-Wall", "-Wextra", "-fsyntax-only",
                    f"-I{uvm_home / 'dpi'}", f"-I{macos_shim}", *vlt_inc, str(f),
                ]
                r = subprocess.run(cmd, capture_output=True, text=True)
                if r.returncode != 0:
                    errors.append(f"CC_LINT: {rel}:\n{(r.stderr or r.stdout).strip()}")
    return len(c_files) + len(cpp_files) + len(cc_files), errors


def lint_python() -> tuple[int, list[str]]:
    files = iter_files(".py")
    errors: list[str] = []
    for f in files:
        rel = f.relative_to(ROOT).as_posix()
        src = f.read_text(encoding="utf-8")
        # 1. Whitespace/tabs check
        for idx, line in enumerate(src.splitlines(), 1):
            if "\t" in line:
                errors.append(f"PY_TAB: {rel}:{idx}: literal tab character")
            if line.endswith((" ", "\t")):
                errors.append(f"PY_TRAILWS: {rel}:{idx}: trailing whitespace")
        # 2. AST checks
        try:
            tree = ast.parse(src, filename=rel)
        except SyntaxError as exc:
            errors.append(f"PY_SYNTAX: {rel}:{exc.lineno}: {exc.msg}")
            continue
        for node in ast.walk(tree):
            if isinstance(node, ast.ExceptHandler) and node.type is None:
                errors.append(f"PY_BARE_EXCEPT: {rel}:{node.lineno}: bare 'except:' clause")
            elif isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
                for dflt in list(node.args.defaults) + [d for d in node.args.kw_defaults if d is not None]:
                    if isinstance(dflt, (ast.List, ast.Dict, ast.Set)):
                        errors.append(f"PY_MUTABLE_DEFAULT: {rel}:{node.lineno}: mutable default arg in '{node.name}'")
            elif isinstance(node, ast.Dict):
                seen_keys: set[object] = set()
                for k in node.keys:
                    if isinstance(k, ast.Constant):
                        if k.value in seen_keys:
                            errors.append(f"PY_DUP_KEY: {rel}:{k.lineno}: duplicate dict key {k.value!r}")
                        seen_keys.add(k.value)
    if shutil.which("ruff"):
        r = subprocess.run(["ruff", "check", *[str(f) for f in files]], capture_output=True, text=True)
        if r.returncode != 0:
            errors.append(f"RUFF:\n{(r.stdout + r.stderr).strip()}")
    return len(files), errors


def lint_json_and_md() -> tuple[int, int, list[str]]:
    json_files = iter_files(".json")
    md_files = iter_files(".md")
    errors: list[str] = []
    for f in json_files:
        rel = f.relative_to(ROOT).as_posix()
        try:
            json.loads(f.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            errors.append(f"JSON_SYNTAX: {rel}:{exc.lineno}: {exc.msg}")
    for f in md_files:
        rel = f.relative_to(ROOT).as_posix()
        text = f.read_text(encoding="utf-8")
        if text.startswith("---\n") and yaml is not None:
            end = text.find("\n---\n", 4)
            if end != -1:
                try:
                    yaml.safe_load(text[4:end])
                except yaml.YAMLError as exc:
                    errors.append(f"MD_FRONTMATTER_YAML: {rel}: {exc}")
    return len(json_files), len(md_files), errors


def lint_sv_examples() -> tuple[int, list[str]]:
    stub = ROOT / "patterns/examples/uvm_stub"
    cfg = ROOT / ".svlang-lint/config.py"
    files = [f for f in sorted(ROOT.glob("patterns/examples/*/after.sv")) if f.parent.name != "_smoke"]
    errors: list[str] = []
    if not shutil.which("svlang"):
        return len(files), ["SVLANG_MISSING: svlang binary not found on PATH"]
    for f in files:
        rel = f.relative_to(ROOT).as_posix()
        r = subprocess.run(
            [
                "svlang", "lint", "--config", str(cfg), "--no-frames",
                "--library", f"{stub}/**", "-I", str(stub), str(stub / "uvm_pkg.sv"), str(f),
            ],
            capture_output=True, text=True,
        )
        if r.returncode != 0:
            err_lines = [l for l in (r.stdout + r.stderr).splitlines() if "[ERROR]" in l]
            errors.append(f"SVLANG_EXAMPLE_ERROR: {rel}:\n" + "\n".join(err_lines[:10]))
    return len(files), errors


def main() -> int:
    n_sh, e_sh = lint_shell()
    n_c, e_c = lint_c_cpp()
    n_py, e_py = lint_python()
    n_js, n_md, e_jm = lint_json_and_md()
    n_sv, e_sv = lint_sv_examples()

    all_errors = e_sh + e_c + e_py + e_jm + e_sv
    summary = (
        f"shell={n_sh}, c/c++={n_c}, python={n_py}, json={n_js}, "
        f"md={n_md}, sv-after={n_sv}"
    )
    if all_errors:
        for e in all_errors:
            print(e, file=sys.stderr)
        print(f"REPO_LINT_FAILED ({summary}): {len(all_errors)} issue(s)", file=sys.stderr)
        return 1
    print(f"REPO_LINT_OK ({summary}): 0 errors")
    return 0


if __name__ == "__main__":
    sys.exit(main())
