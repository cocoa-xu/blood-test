#!/usr/bin/env bash
source /home/cocoa/blood-audit/scripts/common.sh
show_hdr "SUITE 01: Blood std.compress.deflate vs libdeflate v1.27 (Silesia-12, 211.9 MB)"
show_sys
show_isa zlib-blood-v3 zlib-blood-native zlib-libdeflate-crippled zlib-libdeflate-cmake-stock zlib-libdeflate-cmake-native

FILES=$(LC_ALL=C ls -1 "$DATA/silesia" | sort | sed "s|^|$DATA/silesia/|")
mkdir -p "$ROOT/ws/zdump"
"$BIN/zlib-libdeflate-cmake-native" zc 1 6 "$ROOT/ws/zdump" $FILES 2>/dev/null >/dev/null

show_hdr "1a. Bare-metal A/A noise control (zlib-blood-v3 vs self, 10 runs, pinned CPU 2)"
run_cmd "taskset -c 2 $BIN/bbench --runs 10 --warmup 3 --order abba --verify --json $REC/01_zlib_aa.json \
  -n blood-v3-a '$BIN/zlib-blood-v3 zd 1 6 $ROOT/ws/zdump $FILES' \
  -n blood-v3-b '$BIN/zlib-blood-v3 zd 1 6 $ROOT/ws/zdump $FILES'"

show_hdr "1b. Decompress 3x Silesia-12 (crippled v3 vs stock vs native AVX-512 libdeflate vs Blood)"
run_cmd "taskset -c 2 $BIN/bbench --runs 10 --warmup 3 --order abba --verify --json $REC/01_zlib_decompress.json \
  -n blood-v3        '$BIN/zlib-blood-v3 zd 3 6 $ROOT/ws/zdump $FILES' \
  -n blood-native    '$BIN/zlib-blood-native zd 3 6 $ROOT/ws/zdump $FILES' \
  -n ld-crippled-v3  '$BIN/zlib-libdeflate-crippled zd 3 6 $ROOT/ws/zdump $FILES' \
  -n ld-cmake-stock  '$BIN/zlib-libdeflate-cmake-stock zd 3 6 $ROOT/ws/zdump $FILES' \
  -n ld-cmake-native '$BIN/zlib-libdeflate-cmake-native zd 3 6 $ROOT/ws/zdump $FILES'"

show_hdr "1c. Compress Silesia-12 L1 / L6 / L9 + exact output sizes"
for lvl in 1 6 9; do
  bsz=$("$BIN/zlib-blood-v3" zc 1 $lvl - $FILES 2>&1 >/dev/null | grep -oE '[0-9]+' | tail -n 1 || true)
  lsz=$("$BIN/zlib-libdeflate-cmake-native" zc 1 $lvl - $FILES 2>&1 >/dev/null | grep -oE '[0-9]+' | tail -n 1 || true)
  printf "  Level %d compressed bytes: blood=%s  libdeflate=%s\n" "$lvl" "$bsz" "$lsz"
done
echo
run_cmd "taskset -c 2 $BIN/bbench --runs 10 --warmup 3 --order abba --verify --json $REC/01_zlib_compress_l1.json \
  -n blood-l1-v3     '$BIN/zlib-blood-v3 zc 1 1 - $FILES' \
  -n ld-crippled-l1  '$BIN/zlib-libdeflate-crippled zc 1 1 - $FILES' \
  -n ld-native-l1    '$BIN/zlib-libdeflate-cmake-native zc 1 1 - $FILES'"

run_cmd "taskset -c 2 $BIN/bbench --runs 10 --warmup 3 --order abba --verify --json $REC/01_zlib_compress_l6.json \
  -n blood-l6-v3     '$BIN/zlib-blood-v3 zc 1 6 - $FILES' \
  -n blood-l6-native '$BIN/zlib-blood-native zc 1 6 - $FILES' \
  -n ld-crippled-l6  '$BIN/zlib-libdeflate-crippled zc 1 6 - $FILES' \
  -n ld-native-l6    '$BIN/zlib-libdeflate-cmake-native zc 1 6 - $FILES'"

run_cmd "taskset -c 2 $BIN/bbench --runs 5 --warmup 2 --order abba --verify --json $REC/01_zlib_compress_l9.json \
  -n blood-l9-v3     '$BIN/zlib-blood-v3 zc 1 9 - $FILES' \
  -n ld-crippled-l9  '$BIN/zlib-libdeflate-crippled zc 1 9 - $FILES' \
  -n ld-native-l9    '$BIN/zlib-libdeflate-cmake-native zc 1 9 - $FILES'"
