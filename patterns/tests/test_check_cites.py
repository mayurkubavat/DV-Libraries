import pathlib
from check_cites import bib_keys, cited_keys, main

BIB = "@article{fowler2004di,\n title={x}}\n@book{gamma1994, title={y}}\n@misc{unused2020, title={z}}\n"

def test_keys_and_report(tmp_path, capsys):
    (tmp_path / "refs.bib").write_text(BIB)
    d = tmp_path / "paper"; d.mkdir()
    (d / "01.md").write_text("Text [@fowler2004di; @gamma1994] and [-@missing2001].")
    assert bib_keys(tmp_path / "refs.bib") == {"fowler2004di", "gamma1994", "unused2020"}
    assert cited_keys([d]) == {"fowler2004di", "gamma1994", "missing2001"}
    rc = main(str(tmp_path / "refs.bib"), [str(d)])
    out = capsys.readouterr().out
    assert rc == 1 and "MISSING missing2001" in out and "UNUSED unused2020" in out

def test_clean_run_returns_zero(tmp_path, capsys):
    (tmp_path / "refs.bib").write_text(BIB.replace("@misc{unused2020, title={z}}\n", ""))
    d = tmp_path / "paper"; d.mkdir()
    (d / "01.md").write_text("[@fowler2004di] [@gamma1994]")
    assert main(str(tmp_path / "refs.bib"), [str(d)]) == 0

def test_template_files_are_skipped(tmp_path, capsys):
    (tmp_path / "refs.bib").write_text(BIB)
    d = tmp_path / "catalog"; d.mkdir()
    (d / "TEMPLATE-x.md").write_text("[@ghost]")
    (d / "normal.md").write_text("[@fowler2004di]")
    cited = cited_keys([d])
    assert "ghost" not in cited
    assert "fowler2004di" in cited

def test_email_like_token_is_not_a_citation(tmp_path):
    d = tmp_path / "paper"; d.mkdir()
    (d / "x.md").write_text("Contact [a@siemens.com] and cite [@fowler2004di; see @gamma1994].")
    assert cited_keys([d]) == {"fowler2004di", "gamma1994"}
