#!/usr/bin/env bash
set -euo pipefail

SIM_BIN="$1"
BUILD_DIR="$2"
mkdir -p "$BUILD_DIR/logs"

expect_clean() {
  local name="$1"
  shift
  local log="$BUILD_DIR/logs/${name}.log"
  "$SIM_BIN" "$@" > "$log" 2>&1
  if ! grep -Eq "^UVM_ERROR :[[:space:]]+0$" "$log"; then
    echo "FAIL [$name]: expected 0 UVM_ERROR"
    cat "$log"
    exit 1
  fi
  if ! grep -Eq "^UVM_FATAL :[[:space:]]+0$" "$log"; then
    echo "FAIL [$name]: expected 0 UVM_FATAL"
    cat "$log"
    exit 1
  fi
  echo "PASS [$name]"
}

expect_uvm_err() {
  local name="$1"
  local pattern="$2"
  shift 2
  local log="$BUILD_DIR/logs/${name}.log"
  "$SIM_BIN" "$@" > "$log" 2>&1 || true
  if grep -Eq "\\[CHK\\]" "$log"; then
    echo "FAIL [$name]: assertion [CHK] failed"
    cat "$log"
    exit 1
  fi
  if grep -Eq "^UVM_ERROR :[[:space:]]+0$" "$log"; then
    echo "FAIL [$name]: expected non-zero UVM_ERROR"
    cat "$log"
    exit 1
  fi
  if ! grep -Eq "^UVM_FATAL :[[:space:]]+0$" "$log"; then
    if ! grep -Eq "\\[BUILDERR\\]" "$log"; then
      echo "FAIL [$name]: unexpected non-BUILDERR UVM_FATAL"
      cat "$log"
      exit 1
    fi
  fi
  if ! grep -Eq "$pattern" "$log"; then
    echo "FAIL [$name]: missing expected pattern '$pattern'"
    cat "$log"
    exit 1
  fi
  echo "PASS [$name]"
}

expect_clean pos_good \
  +UVM_TESTNAME=std_uvm_config_pos_test \
  '+uvm_set_config_int=uvm_test_top.env,num_txn,50' \
  '+uvm_set_config_int=uvm_test_top.env.cfg,max_len,200' \
  '+uvm_set_config_string=uvm_test_top.env.cfg,burst,WRAP' \
  '+uvm_set_config_string=uvm_test_top.env.cfg,tag,pcie_gen5' \
  '+uvm_set_config_int=uvm_test_top.env.cfg.sub_cfg,credits,32' \
  +NUM_TXN=250 \
  +SIGNED_OFF=-42 \
  +BASE_ADDR=0x80_0000_1234 \
  +FAST \
  +MODE=WRAP \
  +SCALE=1.5 \
  +TIMEOUT=250us \
  +FINE_DELAY=750ps \
  +LANES=0,1,2,3 \
  +EXTRA_OK=1 \
  +SIM_TRACE=1

expect_uvm_err neg_width_overflow \
  "\\[STD_CFG\\].*max_len.*overflows 8-bit field width" \
  +UVM_TESTNAME=std_uvm_config_neg_test \
  +NEG_CHECK_PRESERVED \
  '+uvm_set_config_int=*,max_len,999'

expect_uvm_err neg_bad_enum_name \
  "\\[STD_CFG\\].*burst.*'WARP' is not a valid burst_e enum member name" \
  +UVM_TESTNAME=std_uvm_config_neg_test \
  +NEG_CHECK_PRESERVED \
  '+uvm_set_config_string=*,burst,WARP'

expect_uvm_err neg_bad_enum_ord \
  "\\[STD_CFG\\].*burst.*ordinal 3 is not a legal burst_e enum member" \
  +UVM_TESTNAME=std_uvm_config_neg_test \
  +NEG_CHECK_PRESERVED \
  '+uvm_set_config_int=*,burst,3'

expect_uvm_err neg_readonly \
  "\\[STD_CFG\\].*version_ro.*cannot override UVM_READONLY field" \
  +UVM_TESTNAME=std_uvm_config_neg_test \
  +NEG_CHECK_PRESERVED \
  '+uvm_set_config_int=*,version_ro,7'

expect_uvm_err neg_unused_cfg \
  "\\[STD_CFG_UNUSED\\].*scope='uvm_test_top\\.typo' field='x'" \
  +UVM_TESTNAME=std_uvm_config_neg_test \
  '+uvm_set_config_int=uvm_test_top.typo,x,1' \
  '+uvm_set_config_int=uvm_test_top.env,num_tx,99'

grep -Eq "\\[STD_CFG_UNUSED\\].*did you mean uvm_test_top\\.env,num_txn\\?" \
  "$BUILD_DIR/logs/neg_unused_cfg.log" || {
  echo "FAIL [neg_unused_cfg]: missing Levenshtein suggestion"
  cat "$BUILD_DIR/logs/neg_unused_cfg.log"
  exit 1
}

expect_uvm_err neg_plusarg_enum \
  "\\[STD_PLUSARG\\].*\\+MODE=WARP.*did you mean WRAP\\?" \
  +UVM_TESTNAME=std_uvm_config_neg_test \
  +MODE=WARP

expect_uvm_err neg_plusarg_typo \
  "\\[STD_PLUSARG\\].*Unrecognized plusarg '\\+TYPO_ARG=1'" \
  +UVM_TESTNAME=std_uvm_config_neg_test \
  +TYPO_ARG=1 \
  +NUM_TX=77

grep -Eq "\\[STD_PLUSARG\\].*did you mean \\+NUM_TXN\\?" \
  "$BUILD_DIR/logs/neg_plusarg_typo.log" || {
  echo "FAIL [neg_plusarg_typo]: missing +NUM_TXN Levenshtein suggestion"
  cat "$BUILD_DIR/logs/neg_plusarg_typo.log"
  exit 1
}

echo "ALL std_uvm_config TESTS PASSED"
