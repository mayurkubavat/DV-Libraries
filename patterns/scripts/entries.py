"""Load and validate catalog entries (Markdown with YAML front matter)."""
from __future__ import annotations
import pathlib, re
from dataclasses import dataclass, field
import yaml
from wordcount import count_words

KINDS = {"pattern", "antipattern", "smell"}
EVIDENCE = {"strong", "moderate", "contested"}
PATTERN_SECTIONS = ["Intent", "Problem and forces", "Structure", "Worked example", "Consequences",
                    "When not to use it", "Smell it prevents", "Known uses", "SE origin and evidence"]
SMELL_SECTIONS = ["Symptom", "Why it happens in DV", "Cost", "Worked example", "Refactoring", "Detection hint"]
LIST_FIELDS = ["se_principles", "fixes", "fixed_by", "se_origin", "dv_known_uses"]
FM_RE = re.compile(r"\A---\n(.*?)\n---\n(.*)\Z", re.S)
PATTERN_WORDS = (900, 1600)
SMELL_WORDS = (400, 750)

def section_text(body: str, heading: str) -> str:
    out, on = [], False
    for line in body.splitlines():
        if line.startswith("## "):
            on = line[3:].strip() == heading
            continue
        if on:
            out.append(line)
    return "\n".join(out)

@dataclass
class Entry:
    id: str; kind: str; name: str; chapter: int; layer: str
    se_principles: list[str] = field(default_factory=list)
    fixes: list[str] = field(default_factory=list)
    fixed_by: list[str] = field(default_factory=list)
    evidence: str = ""
    se_origin: list[str] = field(default_factory=list)
    dv_known_uses: list[str] = field(default_factory=list)
    example: str | None = None
    path: pathlib.Path = pathlib.Path()
    body: str = ""

def parse_entry(path: pathlib.Path) -> Entry:
    m = FM_RE.match(path.read_text())
    if not m:
        raise ValueError(f"{path}: no YAML front matter")
    fm = yaml.safe_load(m.group(1)) or {}
    for k in LIST_FIELDS:
        fm.setdefault(k, [])
    return Entry(id=str(fm.get("id", "")), kind=str(fm.get("kind", "")), name=str(fm.get("name", "")),
                 chapter=int(fm.get("chapter", 0)), layer=str(fm.get("layer", "")),
                 se_principles=list(fm["se_principles"]), fixes=list(fm["fixes"]), fixed_by=list(fm["fixed_by"]),
                 evidence=str(fm.get("evidence", "")), se_origin=list(fm["se_origin"]),
                 dv_known_uses=list(fm["dv_known_uses"]), example=fm.get("example"), path=path, body=m.group(2))

def load_entries(catalog_dir: pathlib.Path) -> list[Entry]:
    out = []
    for p in sorted(catalog_dir.glob("*.md")):
        if p.name.startswith("TEMPLATE-") or p.stem.isupper():
            continue
        out.append(parse_entry(p))
    return out

def sections(body: str) -> list[str]:
    return [l[3:].strip() for l in body.splitlines() if l.startswith("## ")]

def validate_entry(e: Entry, by_id: dict[str, Entry], repo_root: pathlib.Path) -> list[str]:
    v = []
    if e.kind not in KINDS: v.append(f"{e.id}: kind must be one of {sorted(KINDS)}")
    if e.evidence not in EVIDENCE: v.append(f"{e.id}: evidence must be one of {sorted(EVIDENCE)}")
    if e.path.stem != e.id: v.append(f"{e.id}: file name must equal id")
    if not e.name or not e.layer or e.chapter < 5 or e.chapter > 12: v.append(f"{e.id}: name, layer, chapter 5-12 required")
    if not e.se_origin: v.append(f"{e.id}: at least one se_origin key required")
    if not e.dv_known_uses: v.append(f"{e.id}: at least one dv_known_uses key required")
    for ref in e.fixes + e.fixed_by:
        if ref not in by_id: v.append(f"{e.id}: unknown entry id in fixes/fixed_by: {ref}")
    want = PATTERN_SECTIONS if e.kind == "pattern" else SMELL_SECTIONS
    have = sections(e.body)
    for s in want:
        if s not in have: v.append(f"{e.id}: missing section '{s}'")
    dups = sorted({s for s in have if have.count(s) > 1 and s in want})
    for s in dups:
        v.append(f"{e.id}: duplicate section '{s}'")
    if not dups and [s for s in have if s in want] != [s for s in want if s in have]:
        v.append(f"{e.id}: sections out of order")
    if e.kind == "pattern":
        if not e.fixes: v.append(f"{e.id}: pattern must name at least one smell in fixes")
        if not e.example: v.append(f"{e.id}: pattern must declare an example directory")
        else:
            d = repo_root / e.example
            for f in ("before.sv", "after.sv", "README.md"):
                if not (d / f).exists(): v.append(f"{e.id}: example file missing: {e.example}/{f}")
    else:
        if not e.fixed_by: v.append(f"{e.id}: smell must name at least one pattern in fixed_by")
    lo, hi = PATTERN_WORDS if e.kind == "pattern" else SMELL_WORDS
    n = count_words(e.body)
    if n < lo: v.append(f"{e.id}: {n} words, below the {lo} minimum")
    if n > hi: v.append(f"{e.id}: {n} words, above the {hi} cap")
    if e.kind == "pattern":
        prevents = section_text(e.body, "Smell it prevents")
        for f in e.fixes:
            if f in by_id and by_id[f].name not in prevents:
                v.append(f"{e.id}: 'Smell it prevents' must name {by_id[f].name}")
    else:
        refac = section_text(e.body, "Refactoring")
        for f in e.fixed_by:
            if f in by_id and by_id[f].name not in refac:
                v.append(f"{e.id}: 'Refactoring' must name {by_id[f].name}")
    return v
