#!/usr/bin/env bash
source /home/cocoa/blood-audit/scripts/common.sh
show_hdr "SUITE 04: 1BRC (Blood's own bench/1brc: blood_1brc vs c_1brc vs rust_1brc)"
show_sys
show_isa blood_1brc_v3_thin blood_1brc_native_thin c_1brc_v3_thin c_1brc_native_thin rust_1brc_v3_thin rust_1brc_native_thin

show_hdr "4a. 10M rows strict 1T (pinned CPU 2; note blood_1brc_native AVX-512 regression!)"
run_cmd "taskset -c 2 $BIN/bbench --runs 10 --warmup 3 --order abba --verify --json $REC/04_1brc_10m_1t.json \
  -n blood-1brc-v3   '$BIN/blood_1brc_v3_thin $DATA/1brc/measurements_10m.txt' \
  -n blood-1brc-nat  '$BIN/blood_1brc_native_thin $DATA/1brc/measurements_10m.txt' \
  -n rust-1brc-v3    '$BIN/rust_1brc_v3_thin $DATA/1brc/measurements_10m.txt' \
  -n rust-1brc-nat   '$BIN/rust_1brc_native_thin $DATA/1brc/measurements_10m.txt'"

show_hdr "4b. 1 Billion Rows (12.85 GiB, warm page cache, all 64 physical EPYC 9554 cores)"
run_cmd "$BIN/bbench --runs 10 --warmup 3 --order abba --verify --json $REC/04_1brc_1b_mt.json \
  -n blood-1brc-v3   '$BIN/blood_1brc_v3_thin $DATA/1brc/measurements_1b.txt' \
  -n blood-1brc-nat  '$BIN/blood_1brc_native_thin $DATA/1brc/measurements_1b.txt' \
  -n c-1brc-v3       '$BIN/c_1brc_v3_thin $DATA/1brc/measurements_1b.txt' \
  -n c-1brc-nat      '$BIN/c_1brc_native_thin $DATA/1brc/measurements_1b.txt' \
  -n rust-1brc-v3    '$BIN/rust_1brc_v3_thin $DATA/1brc/measurements_1b.txt' \
  -n rust-1brc-nat   '$BIN/rust_1brc_native_thin $DATA/1brc/measurements_1b.txt'"
