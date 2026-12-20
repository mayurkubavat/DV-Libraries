"""Render appendix indexes A (by SE principle), B (by smell), C (by evidence tier)."""
import pathlib, sys
from collections import defaultdict
from entries import load_entries

def link(e): return f"[{e.name}](../catalog/{e.id}.md)"

def render_all(entries):
    by_id = {e.id: e for e in entries}
    a = ["# Appendix A: Index by software-engineering principle", ""]
    groups = defaultdict(list)
    for e in entries:
        for p in e.se_principles: groups[p].append(e)
    for p in sorted(groups):
        a.append(f"## {p}"); a.append("")
        for e in sorted(groups[p], key=lambda x: (x.chapter, x.name)):
            a.append(f"- {link(e)} (chapter {e.chapter}, {e.kind})")
        a.append("")
    b = ["# Appendix B: Index by smell", "", "| Smell | Fixed by | Chapter |", "|---|---|---|"]
    for e in sorted(entries, key=lambda x: (x.chapter, x.name)):
        if e.kind == "pattern": continue
        fixers = ", ".join(by_id[f].name for f in e.fixed_by if f in by_id)
        b.append(f"| {e.name} | {fixers} | {e.chapter} |")
    b.append("")
    c = ["# Appendix C: Index by evidence tier", ""]
    for tier in ("strong", "moderate", "contested"):
        c.append(f"## {tier.capitalize()}"); c.append("")
        for e in sorted(entries, key=lambda x: (x.chapter, x.kind, x.name)):
            if e.evidence == tier: c.append(f"- {link(e)} (chapter {e.chapter}, {e.kind})")
        c.append("")
    return {"appendix-a-by-principle.md": "\n".join(a), "appendix-b-by-smell.md": "\n".join(b),
            "appendix-c-by-evidence.md": "\n".join(c)}

if __name__ == "__main__":
    catalog, paper = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    paper.mkdir(parents=True, exist_ok=True)
    for name, text in render_all(load_entries(catalog)).items():
        (paper / name).write_text(text)
        print(f"wrote {paper / name}")
