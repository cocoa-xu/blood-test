#!/usr/bin/env bash
source /home/cocoa/blood-audit/scripts/common.sh
show_hdr "SUITE 03: Blood bgrep vs ripgrep 16.0.0 (Linux 6.12: 86,618 files + single-file 132 MB)"
show_sys
show_isa bgrep-v3 bgrep-native rg-v3 rg-native
run_cmd "$BIN/rg-native --version | head -n 2"

show_hdr "3a. Exposing the --sort path 1-thread trap on ripgrep (Linux 6.12)"
run_cmd "$BIN/bbench --runs 10 --warmup 3 --order abba --verify-sort --json $REC/03_grep_sort_trap.json \
  -n bgrep-sort      '$BIN/bgrep-native -c --sort path PM_RESUME $DATA/grep/linux-6.12' \
  -n rg-sort-trap    '$BIN/rg-native --no-config --color=never --no-heading -c --sort path PM_RESUME $DATA/grep/linux-6.12' \
  -n rg-nosort-fair  '$BIN/rg-native --no-config --color=never --no-heading -c PM_RESUME $DATA/grep/linux-6.12'"

show_hdr "3b. Thread-matched MT (-j 12) literal search: PM_RESUME across Linux 6.12"
run_cmd "$BIN/bbench --runs 10 --warmup 3 --order abba --verify-sort --json $REC/03_grep_linux_pm_j12.json \
  -n bgrep-v3-j12    '$BIN/bgrep-v3 -j 12 -n PM_RESUME $DATA/grep/linux-6.12' \
  -n bgrep-nat-j12   '$BIN/bgrep-native -j 12 -n PM_RESUME $DATA/grep/linux-6.12' \
  -n rg-v3-j12       '$BIN/rg-v3 --no-config --color=never --no-heading -j 12 -n PM_RESUME $DATA/grep/linux-6.12' \
  -n rg-nat-j12      '$BIN/rg-native --no-config --color=never --no-heading -j 12 -n PM_RESUME $DATA/grep/linux-6.12'"

show_hdr "3c. Strict 1T (-j 1, pinned CPU 2) literal search: PM_RESUME across Linux 6.12"
run_cmd "taskset -c 2 $BIN/bbench --runs 10 --warmup 3 --order abba --verify-sort --json $REC/03_grep_linux_pm_j1.json \
  -n bgrep-nat-j1    '$BIN/bgrep-native -j 1 -n PM_RESUME $DATA/grep/linux-6.12' \
  -n rg-nat-j1       '$BIN/rg-native --no-config --color=never --no-heading -j 1 -n PM_RESUME $DATA/grep/linux-6.12'"

show_hdr "3d. Single-file pure search (132 MB, 0 dir-walk syscalls, -j 1 pinned CPU 2)"
run_cmd "taskset -c 2 $BIN/bbench --runs 10 --warmup 3 --order abba --verify --json $REC/03_grep_singlefile_j1.json \
  -n bgrep-v3-1f-j1  '$BIN/bgrep-v3 -j 1 -c Hamburg $DATA/1brc/measurements_10m.txt' \
  -n bgrep-nat-1f-j1 '$BIN/bgrep-native -j 1 -c Hamburg $DATA/1brc/measurements_10m.txt' \
  -n rg-v3-1f-j1     '$BIN/rg-v3 --no-config --color=never --no-heading -j 1 -c Hamburg $DATA/1brc/measurements_10m.txt' \
  -n rg-nat-1f-j1    '$BIN/rg-native --no-config --color=never --no-heading -j 1 -c Hamburg $DATA/1brc/measurements_10m.txt'"

show_hdr "3e. Literal-free Unicode regex (Linux 6.12, -j 12 matched MT)"
run_cmd "$BIN/bbench --runs 10 --warmup 3 --order abba --verify-sort --json $REC/03_grep_linux_w5_j12.json \
  -n bgrep-nat-w5    '$BIN/bgrep-native -j 12 -n \"\\w{5}\\s+\\w{5}\\s+\\w{5}\\s+\\w{5}\\s+\\w{5}\" $DATA/grep/linux-6.12' \
  -n rg-nat-w5       '$BIN/rg-native --no-config --color=never --no-heading -j 12 -n \"\\w{5}\\s+\\w{5}\\s+\\w{5}\\s+\\w{5}\\s+\\w{5}\" $DATA/grep/linux-6.12'"
