from entries import Entry
from assemble_chapter import assemble, demote
from wordcount import count_words

def test_assemble_orders_patterns_then_smells():
    p = Entry(id="cfg-b", kind="pattern", name="B", chapter=6, layer="c", evidence="strong", body="## Intent\n\nx\n")
    s = Entry(id="cfg-a", kind="smell", name="A", chapter=6, layer="c", evidence="moderate", body="## Symptom\n\ny\n")
    out = assemble(6, "# Configuration\n\nintro\n", [s, p])
    assert out.index("## B") < out.index("## A")
    assert "*Evidence: strong.*" in out and "### Intent" in out

def test_count_words_skips_code():
    assert count_words("one two\n```\ncode here\n```\nthree") == 3

def test_demote_leaves_fenced_headings_alone():
    body = "## Intent\n\n```systemverilog\n## not a heading\n```\n\n## Structure\n"
    out = demote(body)
    assert "### Intent" in out and "### Structure" in out
    assert "\n## not a heading\n" in out
    assert "### not a heading" not in out

def test_count_words_unclosed_fence_excludes_trailing_code():
    assert count_words("one two\n```\ncode here more") == 2
