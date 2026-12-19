#!/usr/bin/env bash
set -euo pipefail

SIM_BIN="$1"
BUILD_DIR="$2"
mkdir -p "$BUILD_DIR/logs"

# 1. Sequential + parallel +UVM_SEQUENCE=seq_a;seq_b|seq_c with JSON summary
LOG1="$BUILD_DIR/logs/seq_chain_parallel.log"
SUM1="$BUILD_DIR/logs/sim_summary_seq.json"
rm -f "$SUM1"
"$SIM_BIN" \
  +UVM_TESTNAME=demo_base_test \
  '+UVM_SEQUENCE=seq_a;seq_b|seq_c' \
  "+SIM_SUMMARY=$SUM1" > "$LOG1" 2>&1

grep -Eq "^UVM_ERROR :[[:space:]]+0$" "$LOG1" || { echo "FAIL [seq_chain_parallel]: UVM_ERROR != 0"; cat "$LOG1"; exit 1; }
grep -Eq "^UVM_FATAL :[[:space:]]+0$" "$LOG1" || { echo "FAIL [seq_chain_parallel]: UVM_FATAL != 0"; cat "$LOG1"; exit 1; }
python3 - "$SUM1" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
assert data["status"] == "PASS", data
assert data["test_name"] == "demo_base_test", data
assert data["sequence_spec"] == "seq_a;seq_b|seq_c", data
assert data["uvm_errors"] == 0 and data["uvm_fatals"] == 0, data
assert data["sim_time_ns"] == 180 and data["sim_time_ps"] == 180000, data
assert data["heartbeat_pings"] == 3, data
PY
echo "PASS [seq_chain_parallel]"

# 2. Heartbeat passing when monitor pings every 50ns inside 200ns window
LOG2="$BUILD_DIR/logs/hb_pass.log"
SUM2="$BUILD_DIR/logs/sim_summary_hb_pass.json"
rm -f "$SUM2"
"$SIM_BIN" \
  +UVM_TESTNAME=demo_base_test \
  '+UVM_SEQUENCE=seq_a;seq_b|seq_c' \
  +HB_EN \
  +MON_PING_EN \
  "+SIM_SUMMARY=$SUM2" > "$LOG2" 2>&1

grep -Eq "^UVM_ERROR :[[:space:]]+0$" "$LOG2" || { echo "FAIL [hb_pass]: UVM_ERROR != 0"; cat "$LOG2"; exit 1; }
grep -Eq "^UVM_FATAL :[[:space:]]+0$" "$LOG2" || { echo "FAIL [hb_pass]: UVM_FATAL != 0"; cat "$LOG2"; exit 1; }
python3 - "$SUM2" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
assert data["status"] == "PASS", data
assert data["sim_time_ns"] == 180, data
assert data["heartbeat_pings"] >= 6, data
PY
echo "PASS [hb_pass]"

# 3. Heartbeat failing with STD_HB_TIMEOUT UVM_FATAL when sequence stalls past 200ns
LOG3="$BUILD_DIR/logs/hb_timeout.log"
SUM3="$BUILD_DIR/logs/sim_summary_hb_fail.json"
rm -f "$SUM3"
"$SIM_BIN" \
  +UVM_TESTNAME=demo_base_test \
  +UVM_SEQUENCE=stall_seq \
  +HB_EN \
  "+SIM_SUMMARY=$SUM3" > "$LOG3" 2>&1 || true

grep -Eq "\\[STD_HB_TIMEOUT\\].*No required heartbeat within 200ns.*Silent=\\[uvm_test_top\\.env\\.mon\\].*ActiveObjections=\\[uvm_test_top\\(1\\)\\]" "$LOG3" || {
  echo "FAIL [hb_timeout]: missing STD_HB_TIMEOUT diagnostic"
  cat "$LOG3"
  exit 1
}
python3 - "$SUM3" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
assert data["status"] == "FAIL", data
assert data["uvm_fatals"] == 1, data
assert data["sim_time_ns"] == 200, data
PY
echo "PASS [hb_timeout]"

# 4. Unknown factory sequence fails fast with STD_SEQ_UNKNOWN UVM_FATAL
LOG4="$BUILD_DIR/logs/unknown_seq.log"
SUM4="$BUILD_DIR/logs/sim_summary_unknown_seq.json"
rm -f "$SUM4"
"$SIM_BIN" \
  +UVM_TESTNAME=demo_base_test \
  +UVM_SEQUENCE=nonexistent_vseq \
  "+SIM_SUMMARY=$SUM4" > "$LOG4" 2>&1 || true

grep -Eq "\\[STD_SEQ_UNKNOWN\\].*Sequence 'nonexistent_vseq' is not registered" "$LOG4" || {
  echo "FAIL [unknown_seq]: missing STD_SEQ_UNKNOWN fatal"
  cat "$LOG4"
  exit 1
}
echo "PASS [unknown_seq]"

echo "ALL std_uvm TESTS PASSED"
