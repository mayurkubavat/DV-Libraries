#!/usr/bin/env python3
"""Validate DV-Libraries Obsidian wikilinks, graph.json integrity, and SV house rules."""

from __future__ import annotations

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
WIKILINK_RE = re.compile(r"\[\[([^\]|#]+)(?:#[^\]|]+)?(?:\|[^\]]+)?\]\]")
FORBIDDEN_SV_RE = re.compile(r"\b(clocking|modport)\b")
BLOCK_COMMENT_RE = re.compile(r"/\*.*?\*/", re.DOTALL)
LINE_COMMENT_RE = re.compile(r"//[^\n]*")


def strip_sv_comments(text: str) -> str:
    text = BLOCK_COMMENT_RE.sub("", text)
    return LINE_COMMENT_RE.sub("", text)


def check_wikilinks() -> list[str]:
    stems = set()
    for md in ROOT.rglob("*.md"):
        if any(part in {"build", ".venv", ".obsidian", ".git"} for part in md.parts):
            continue
        stems.add(md.stem)

    errors: list[str] = []
    check_dirs = [ROOT / "moc", ROOT / "sources/venues", ROOT / "playbooks", ROOT / "templates"]
    for d in check_dirs:
        if not d.exists():
            continue
        for md in sorted(d.rglob("*.md")):
            rel = md.relative_to(ROOT).as_posix()
            text = md.read_text(encoding="utf-8")
            for target in WIKILINK_RE.findall(text):
                target = target.strip()
                if target not in stems:
                    errors.append(f"BROKEN_WIKILINK: {rel} -> [[{target}]]")
    return errors


NATURALDOCS_HDR_RE = re.compile(
    r"(CLASS|Class|PACKAGE|Package|INTERFACE|Interface|Title|Section|FILE|File|MODULE|Module):"
)


def check_house_rules() -> list[str]:
    errors: list[str] = []
    scan_dirs = [ROOT / "libraries", ROOT / "patterns/examples"]
    for d in scan_dirs:
        if not d.exists():
            continue
        for sv in sorted(list(d.rglob("*.sv")) + list(d.rglob("*.svh"))):
            if any(part in {"build", "obj_dir"} for part in sv.parts):
                continue
            raw = sv.read_text(encoding="utf-8", errors="ignore")
            code = strip_sv_comments(raw)
            rel = sv.relative_to(ROOT).as_posix()
            for m in FORBIDDEN_SV_RE.finditer(code):
                errors.append(f"HOUSE_RULE_VIOLATION ({m.group(1)}): {rel}")
            # Enforce UVM-style NaturalDocs top banner on all production SV/SVH, tests, and pattern after.sv
            if sv.name != "before.sv" and "_smoke" not in sv.parts and "uvm_stub" not in sv.parts:
                head = "\n".join(raw.splitlines()[:20])
                if not NATURALDOCS_HDR_RE.search(head):
                    errors.append(f"MISSING_NATURALDOCS_HEADER: {rel}")
    return errors


def check_graph() -> list[str]:
    graph_path = ROOT / "graph.json"
    if not graph_path.is_file():
        return ["MISSING_GRAPH: graph.json not found (run tools/build_graph_index.py)"]
    data = json.loads(graph_path.read_text(encoding="utf-8"))
    errors: list[str] = []
    for edge in data.get("edges", []):
        if edge.get("resolved") is None:
            errors.append(f"UNRESOLVED_GRAPH_EDGE: {edge['from']} -[{edge['rel']}]-> {edge['to']}")
    return errors


def main() -> int:
    errors = check_wikilinks() + check_house_rules() + check_graph()
    if errors:
        for e in errors:
            print(e, file=sys.stderr)
        print(f"VAULT_CHECK_FAILED: {len(errors)} error(s)", file=sys.stderr)
        return 1
    print("VAULT_CHECK_OK: all wikilinks resolved, graph.json valid, 0 clocking/modport violations")
    return 0


if __name__ == "__main__":
    sys.exit(main())
