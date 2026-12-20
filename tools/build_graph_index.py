#!/usr/bin/env python3
"""Compile DV-Libraries Obsidian notes, patterns, sources, playbooks, and SV libraries into graph.json."""

from __future__ import annotations

import json
import pathlib
import re
import sys

try:
    import yaml
except ImportError:
    yaml = None

ROOT = pathlib.Path(__file__).resolve().parents[1]
WIKILINK_RE = re.compile(r"\[\[([^\]|#]+)(?:#[^\]|]+)?(?:\|[^\]]+)?\]\]")
LIBLINK_RE = re.compile(r"libraries/(std_[a-z0-9_]+|dv_testkit)")


def parse_frontmatter(text: str) -> tuple[dict, str]:
    if not text.startswith("---\n"):
        return {}, text
    end = text.find("\n---\n", 4)
    if end == -1:
        return {}, text
    raw = text[4:end]
    body = text[end + 5 :]
    if yaml is not None:
        data = yaml.safe_load(raw) or {}
        return (data if isinstance(data, dict) else {}), body
    return {}, body


def first_heading(body: str, fallback: str) -> str:
    for line in body.splitlines():
        if line.startswith("# "):
            return line[2:].strip()
    return fallback


def collect_markdown_stems() -> dict[str, str]:
    stems: dict[str, str] = {}
    for md in sorted(ROOT.rglob("*.md")):
        rel = md.relative_to(ROOT).as_posix()
        if any(part in {"build", ".venv", ".obsidian", ".git"} for part in md.parts):
            continue
        stems.setdefault(md.stem, rel)
    return stems


def build_graph() -> dict:
    stems = collect_markdown_stems()
    nodes: list[dict] = []
    edges: list[dict] = []

    def add_md_node(path: pathlib.Path, category: str):
        rel = path.relative_to(ROOT).as_posix()
        text = path.read_text(encoding="utf-8")
        fm, body = parse_frontmatter(text)
        node_id = str(fm.get("id") or path.stem)
        title = str(fm.get("name") or first_heading(body, path.stem))
        kind = str(fm.get("kind") or fm.get("type") or category)

        node = {
            "id": node_id,
            "stem": path.stem,
            "category": category,
            "kind": kind,
            "title": title,
            "path": rel,
        }
        for key in ("layer", "domain", "evidence", "se_principles", "example", "tags"):
            if key in fm and fm[key]:
                node[key] = fm[key]
        nodes.append(node)

        seen_edges: set[tuple[str, str, str]] = set()
        for target_stem in sorted(set(WIKILINK_RE.findall(body))):
            target_stem = target_stem.strip()
            e = (node_id, "links_to", target_stem)
            if e not in seen_edges:
                seen_edges.add(e)
                edges.append({"from": node_id, "rel": "links_to", "to": target_stem, "resolved": stems.get(target_stem)})

        for lib_name in sorted(set(LIBLINK_RE.findall(body))):
            e = (node_id, "references_library", lib_name)
            if e not in seen_edges:
                seen_edges.add(e)
                edges.append({"from": node_id, "rel": "references_library", "to": lib_name, "resolved": f"libraries/{lib_name}"})

        for rel_key in ("fixes", "fixed_by"):
            for target_id in fm.get(rel_key) or []:
                e = (node_id, rel_key, str(target_id))
                if e not in seen_edges:
                    seen_edges.add(e)
                    edges.append({"from": node_id, "rel": rel_key, "to": str(target_id), "resolved": stems.get(str(target_id))})

    # 1. MOCs
    for p in sorted((ROOT / "moc").glob("*.md")):
        add_md_node(p, "moc")

    # 2. Sources
    for p in sorted((ROOT / "sources").rglob("*.md")):
        add_md_node(p, "source")

    # 3. Patterns & Smells
    for p in sorted((ROOT / "patterns/catalog").glob("*.md")):
        if p.name.startswith("TEMPLATE-") or p.name == "PRUNED.md":
            continue
        add_md_node(p, "pattern")

    # 4. Playbooks
    for p in sorted((ROOT / "playbooks").glob("*.md")):
        add_md_node(p, "playbook")

    # 5. Reusable Libraries
    for lib_dir in sorted((ROOT / "libraries").iterdir()):
        if not lib_dir.is_dir():
            continue
        if not (lib_dir.name.startswith("std_") or lib_dir.name == "dv_testkit"):
            continue
        readme = lib_dir / "README.md"
        sv_files = sorted(f.relative_to(ROOT).as_posix() for f in lib_dir.rglob("*.sv"))
        svh_files = sorted(f.relative_to(ROOT).as_posix() for f in lib_dir.rglob("*.svh"))
        title = first_heading(readme.read_text(encoding="utf-8"), lib_dir.name) if readme.is_file() else lib_dir.name
        nodes.append(
            {
                "id": lib_dir.name,
                "stem": lib_dir.name,
                "category": "library",
                "kind": "uvm-bcl-extension" if lib_dir.name.startswith("std_uvm") else ("testkit" if lib_dir.name == "dv_testkit" else "domain-library"),
                "title": title,
                "path": lib_dir.relative_to(ROOT).as_posix(),
                "sv_count": len(sv_files) + len(svh_files),
            }
        )

    return {
        "schema_version": 1,
        "repo": "DV-Libraries",
        "house_rules": {
            "forbidden_sv_constructs": ["clocking", "modport"],
        },
        "counts": {
            "nodes": len(nodes),
            "edges": len(edges),
            "by_category": {
                cat: sum(1 for n in nodes if n["category"] == cat)
                for cat in ("moc", "source", "pattern", "playbook", "library")
            },
        },
        "nodes": nodes,
        "edges": edges,
    }


def main() -> int:
    graph = build_graph()
    out = ROOT / "graph.json"
    out.write_text(json.dumps(graph, indent=2) + "\n", encoding="utf-8")
    c = graph["counts"]
    print(f"Wrote {out.relative_to(ROOT)}: {c['nodes']} nodes, {c['edges']} edges ({c['by_category']})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
