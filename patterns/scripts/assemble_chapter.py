"""Assemble paper/NN-*.md intro plus that chapter's catalog entries into build/chapters/NN.md."""
import pathlib, re, sys
from entries import load_entries

def demote(body):
    out, fence = [], False
    for line in body.splitlines():
        if line.startswith("```"):
            fence = not fence
        out.append(("### " + line[3:]) if (not fence and line.startswith("## ")) else line)
    return "\n".join(out)

def assemble(chapter, intro, entries):
    mine = [e for e in entries if e.chapter == chapter]
    parts = [intro.rstrip(), ""]
    for kind in ("pattern", "smell", "antipattern"):
        for e in sorted((x for x in mine if x.kind == kind), key=lambda x: x.name):
            parts += [f"## {e.name}", "", f"*Evidence: {e.evidence}.*", "", demote(e.body).rstrip(), ""]
    return "\n".join(parts) + "\n"

if __name__ == "__main__":
    catalog, paper, out = (pathlib.Path(a) for a in sys.argv[1:4])
    out.mkdir(parents=True, exist_ok=True)
    entries = load_entries(catalog)
    for intro in sorted(paper.glob("[0-1][0-9]-*.md")):
        n = int(intro.name[:2])
        if 5 <= n <= 12:
            (out / f"{n:02d}.md").write_text(assemble(n, intro.read_text(), entries))
            print(f"wrote {out / f'{n:02d}.md'}")
