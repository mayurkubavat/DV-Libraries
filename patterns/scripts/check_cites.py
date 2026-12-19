"""Cross-check pandoc citations in Markdown against refs.bib keys."""
import pathlib, re, sys

BIB_RE = re.compile(r"^@\w+\s*\{\s*([A-Za-z0-9_:-]+)\s*,", re.M)
CITE_RE = re.compile(r"\[([^\[\]]*@[^\[\]]*)\]")
KEY_RE = re.compile(r"(?<![A-Za-z0-9_.])-?@([A-Za-z0-9_:-]+)")

def bib_keys(path):
    return set(BIB_RE.findall(pathlib.Path(path).read_text()))

def cited_keys(dirs):
    keys = set()
    for d in dirs:
        for p in pathlib.Path(d).rglob("*.md"):
            if p.name.startswith("TEMPLATE-"): continue
            for group in CITE_RE.findall(p.read_text()):
                keys.update(KEY_RE.findall(group))
    return keys

def main(bib, dirs):
    have, used = bib_keys(bib), cited_keys(dirs)
    missing, unused = sorted(used - have), sorted(have - used)
    for k in missing: print(f"MISSING {k}")
    for k in unused: print(f"UNUSED {k}")
    print(f"{len(used)} cited, {len(missing)} missing, {len(unused)} unused")
    return 1 if missing else 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2:]))
