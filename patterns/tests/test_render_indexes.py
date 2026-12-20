import sys
import subprocess
import tempfile
import pathlib
from entries import Entry
from render_indexes import render_all

ROOT = pathlib.Path(__file__).resolve().parents[1]

def E(**kw):
    base = dict(id="x", kind="pattern", name="X", chapter=6, layer="configuration", evidence="strong")
    base.update(kw); return Entry(**base)

def test_indexes():
    p = E(id="cfg-config-object", name="Config Object per Agent", se_principles=["data-clump"], fixes=["cfg-stringly-config"])
    s = E(id="cfg-stringly-config", kind="smell", name="Stringly-Typed Configuration", evidence="strong", fixed_by=["cfg-config-object"])
    out = render_all([p, s])
    assert "## data-clump" in out["appendix-a-by-principle.md"]
    assert "[Config Object per Agent](../catalog/cfg-config-object.md)" in out["appendix-a-by-principle.md"]
    assert "| Stringly-Typed Configuration | Config Object per Agent | 6 |" in out["appendix-b-by-smell.md"]
    assert "## Strong" in out["appendix-c-by-evidence.md"] and "## Contested" in out["appendix-c-by-evidence.md"]

def test_cli_creates_missing_paper_dir():
    with tempfile.TemporaryDirectory() as tmpdir:
        catalog = pathlib.Path(tmpdir) / "catalog"
        catalog.mkdir()
        paper = pathlib.Path(tmpdir) / "paper"
        assert not paper.exists()
        result = subprocess.run([sys.executable, "scripts/render_indexes.py", str(catalog), str(paper)], cwd=ROOT)
        assert result.returncode == 0
        assert (paper / "appendix-a-by-principle.md").exists()
        assert (paper / "appendix-b-by-smell.md").exists()
        assert (paper / "appendix-c-by-evidence.md").exists()
