import pathlib, sys
from entries import load_entries, validate_entry

def main(catalog: str) -> int:
    root = pathlib.Path(catalog).resolve().parent
    es = load_entries(pathlib.Path(catalog))
    by_id = {e.id: e for e in es}
    violations = [x for e in es for x in validate_entry(e, by_id, root)]
    for x in violations: print(x)
    print(f"{len(es)} entries, {len(violations)} violations")
    return 1 if violations else 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
