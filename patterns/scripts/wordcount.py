import pathlib, re, sys

def count_words(text):
    parts = text.split("```")
    prose = " ".join(parts[i] for i in range(0, len(parts), 2))
    return len(prose.split())

if __name__ == "__main__":
    total = 0
    for d in sys.argv[1:]:
        for p in sorted(pathlib.Path(d).glob("*.md")):
            n = count_words(p.read_text()); total += n
            print(f"{n:7d}  {p}")
    print(f"{total:7d}  total")
