import pathlib, textwrap, pytest
from entries import (Entry, parse_entry, load_entries, validate_entry, section_text,
                      PATTERN_SECTIONS, SMELL_SECTIONS, PATTERN_WORDS, SMELL_WORDS)

def write(tmp_path, name, fm, body):
    p = tmp_path / "catalog" / name
    p.parent.mkdir(exist_ok=True)
    p.write_text("---\n" + textwrap.dedent(fm) + "---\n" + body)
    return p

def mk(id, kind, name, body, fixes=(), fixed_by=(), example=None):
    return Entry(id=id, kind=kind, name=name, chapter=6, layer="configuration", fixes=list(fixes),
                 fixed_by=list(fixed_by), evidence="strong", se_origin=["gamma1994"],
                 dv_known_uses=["spear2020cfgdb"], example=example, path=pathlib.Path(f"catalog/{id}.md"), body=body)

def pattern_body_with(prevents_text, words=1000):
    filler = " ".join(["word"] * words)
    parts = []
    for s in PATTERN_SECTIONS:
        parts.append(f"## {s}\n\n" + (prevents_text if s == "Smell it prevents" else "x") + "\n\n")
    parts.append(filler + "\n")
    return "".join(parts)

PATTERN_FM = """\
id: cfg-config-object
kind: pattern
name: Config Object per Agent
chapter: 6
layer: configuration
se_principles: [data-clump, primitive-obsession]
fixes: [cfg-stringly-config]
fixed_by: []
evidence: strong
se_origin: [fowler2018refactoring]
dv_known_uses: [spear2020cfgdb]
example: examples/cfg-config-object
"""
def pattern_body(missing=None):
    return "".join(f"## {s}\n\ntext\n\n" for s in PATTERN_SECTIONS if s != missing)

def test_parse_and_load(tmp_path):
    write(tmp_path, "cfg-config-object.md", PATTERN_FM, pattern_body())
    write(tmp_path, "TEMPLATE-pattern.md", PATTERN_FM, pattern_body())
    es = load_entries(tmp_path / "catalog")
    assert [e.id for e in es] == ["cfg-config-object"]
    assert es[0].evidence == "strong" and es[0].chapter == 6

def test_valid_pattern_has_no_violations(tmp_path):
    smell = mk("cfg-stringly-config", "smell", "Stringly-Typed Configuration", "## Symptom\n\nx\n",
                fixed_by=["cfg-config-object"])
    p = write(tmp_path, "cfg-config-object.md", PATTERN_FM,
              pattern_body_with("It prevents Stringly-Typed Configuration."))
    (tmp_path / "examples/cfg-config-object").mkdir(parents=True)
    for f in ("before.sv", "after.sv", "README.md"):
        (tmp_path / "examples/cfg-config-object" / f).write_text("x")
    e = parse_entry(p)
    by_id = {"cfg-config-object": e, "cfg-stringly-config": smell}
    assert validate_entry(e, by_id, tmp_path) == []

def test_missing_section_and_bad_refs(tmp_path):
    p = write(tmp_path, "cfg-config-object.md", PATTERN_FM.replace("strong", "weak"),
              pattern_body(missing="When not to use it"))
    e = parse_entry(p)
    v = validate_entry(e, {"cfg-config-object": e}, tmp_path)
    assert any("When not to use it" in x for x in v)
    assert any("evidence" in x for x in v)
    assert any("cfg-stringly-config" in x for x in v)   # unknown id in fixes
    assert any("example" in x for x in v)               # example dir missing

def test_smell_requires_fixed_by_and_sections(tmp_path):
    fm = PATTERN_FM.replace("kind: pattern", "kind: smell").replace("fixes: [cfg-stringly-config]", "fixes: []").replace("fixed_by: []", "fixed_by: [cfg-config-object]").replace("example: examples/cfg-config-object\n", "")
    p = write(tmp_path, "cfg-stringly-config.md", fm.replace("id: cfg-config-object", "id: cfg-stringly-config"), "## Symptom\n\nx\n")
    e = parse_entry(p)
    pat = mk("cfg-config-object", "pattern", "Config Object per Agent", "x", fixes=["cfg-stringly-config"])
    v = validate_entry(e, {"cfg-config-object": pat, "cfg-stringly-config": e}, tmp_path)
    assert any("Detection hint" in x for x in v)

def test_section_text_returns_only_that_section():
    body = "## Intent\n\nalpha\n\n## Structure\n\nbeta\n"
    assert section_text(body, "Intent").strip() == "alpha"
    assert section_text(body, "Structure").strip() == "beta"

def test_fix_graph_prose_check(tmp_path):
    smell = mk("cfg-s", "smell", "Stringly Smell", "## Symptom\n\nx\n", fixed_by=["cfg-p"])
    good = mk("cfg-p", "pattern", "Pat", pattern_body_with("It prevents Stringly Smell."), fixes=["cfg-s"], example="examples/cfg-p")
    bad = mk("cfg-p", "pattern", "Pat", pattern_body_with("It prevents nothing named."), fixes=["cfg-s"], example="examples/cfg-p")
    d = tmp_path / "examples/cfg-p"; d.mkdir(parents=True)
    for f in ("before.sv", "after.sv", "README.md"): (d / f).write_text("x")
    by_id = {"cfg-s": smell, "cfg-p": good}
    assert not [v for v in validate_entry(good, by_id, tmp_path) if "Smell it prevents" in v and "must name" in v]
    by_id["cfg-p"] = bad
    assert any("must name Stringly Smell" in v for v in validate_entry(bad, by_id, tmp_path))
    smell_bad = mk("cfg-s", "smell", "Stringly Smell", "".join(f"## {s}\n\nx\n\n" for s in SMELL_SECTIONS), fixed_by=["cfg-p"])
    assert any("Refactoring" in v and "must name Pat" in v for v in validate_entry(smell_bad, by_id, tmp_path))

def test_word_budget(tmp_path):
    smell = mk("cfg-s", "smell", "S", "## Symptom\n\nx\n", fixed_by=["cfg-p"])
    short = mk("cfg-p", "pattern", "P", pattern_body_with("S", words=100), fixes=["cfg-s"], example="examples/cfg-p")
    long_ = mk("cfg-p", "pattern", "P", pattern_body_with("S", words=1700), fixes=["cfg-s"], example="examples/cfg-p")
    by_id = {"cfg-s": smell, "cfg-p": short}
    assert any("words" in v and "below" in v for v in validate_entry(short, by_id, tmp_path))
    by_id["cfg-p"] = long_
    assert any("words" in v and "above" in v for v in validate_entry(long_, by_id, tmp_path))

def test_duplicate_heading_message(tmp_path):
    body = "".join(f"## {s}\n\nx\n\n" for s in PATTERN_SECTIONS) + "## Intent\n\nagain\n"
    e = mk("cfg-p", "pattern", "P", body, fixes=["cfg-s"], example="examples/cfg-p")
    v = validate_entry(e, {"cfg-p": e, "cfg-s": mk("cfg-s", "smell", "S", "x", fixed_by=["cfg-p"])}, tmp_path)
    assert any("duplicate section 'Intent'" in x for x in v)

def test_load_entries_skips_uppercase_stems(tmp_path):
    c = tmp_path / "catalog"; c.mkdir()
    (c / "PRUNED.md").write_text("# Pruned\n")
    (c / "cfg-x.md").write_text("---\nid: cfg-x\nkind: smell\nname: X\nchapter: 6\nlayer: c\nevidence: strong\n---\n## Symptom\n\nx\n")
    assert [e.id for e in load_entries(c)] == ["cfg-x"]
