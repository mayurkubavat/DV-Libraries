#!/bin/sh
# Parse every examples/*/before.sv and after.sv with Verible (mandatory),
# then lint each with Verilator against the UVM stub (best effort, logged).
set -u
EX="${1:-examples}"
STUB="$EX/uvm_stub"
mkdir -p build
LOG="build/verilator.log"
: > "$LOG"
fail=0; n=0
for f in "$EX"/*/before.sv "$EX"/*/after.sv; do
  [ -f "$f" ] || continue
  n=$((n+1))
  if ! verible-verilog-syntax "$f" >/dev/null 2>&1; then
    echo "PARSE_FAIL $f"; verible-verilog-syntax "$f" 2>&1 | head -5; fail=1; continue
  fi
  {
    echo "== $f"
    verilator --lint-only --timing -Wall -Wno-DECLFILENAME -Wno-UNUSED -Wno-MULTITOP \
      -Wno-IMPORTSTAR \
      "+incdir+$STUB" "$STUB/uvm_pkg.sv" "$f" 2>&1 && echo "LINT_OK" || echo "LINT_WARN (see above)"
  } >> "$LOG"
done
[ "$n" -gt 0 ] || { echo "PARSE_FAIL: no example files found under $EX"; exit 1; }
if [ "$fail" -ne 0 ]; then echo "PARSE_FAIL: at least one example does not parse"; exit 1; fi
echo "PARSE_OK $n files"
echo "Verilator results: $LOG"
