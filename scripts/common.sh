#!/usr/bin/env bash
set -euo pipefail
export HOME=/home/cocoa
export USER=cocoa
export LC_ALL=C.UTF-8 LANG=C.UTF-8 TZ=UTC
export PATH="$HOME/.blood/bin:$HOME/.cargo/bin:$PATH"
ROOT=/home/cocoa/blood-audit
BIN=$ROOT/bin
DATA=$ROOT/data
REC=$ROOT/receipts

show_hdr() {
  printf '\n\033[1;36m================================================================================\033[0m\n'
  printf '\033[1;36m  %s\033[0m\n' "$1"
  printf '\033[1;36m================================================================================\033[0m\n\n'
}

run_cmd() {
  printf '\033[1;32mcocoa@epyc-9554:~/blood-audit$\033[0m %s\n' "$1"
  eval "$1"
}

show_sys() {
  run_cmd "lscpu | grep -E 'Model name|Socket|Core|Thread|L3'"
  run_cmd "grep -m1 '^flags' /proc/cpuinfo | tr ' ' '\n' | grep -E '^(avx2|bmi2|pclmulqdq|avx512f|avx512bw|avx512vl|avx512_vnni|vpclmulqdq)$' | tr '\n' ' '; echo"
  run_cmd "uptime"
  run_cmd "blood --version && clang --version | head -n 1 && rustc --version"
}

show_isa() {
  printf '\033[1;32mcocoa@epyc-9554:~/blood-audit$\033[0m objdump ISA & stripped size audit\n'
  printf "%-30s %10s %10s %10s\n" "BINARY" "SIZE_B" "%zmm" "%ymm"
  for nm in "$@"; do
    b="$BIN/$nm"
    sz=$(stat -c%s "$b")
    zmm=$(objdump -d "$b" | grep -c '%zmm' || true)
    ymm=$(objdump -d "$b" | grep -c '%ymm' || true)
    printf "%-30s %10d %10d %10d\n" "$nm" "$sz" "$zmm" "$ymm"
  done
  echo
}
