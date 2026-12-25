#!/usr/bin/env bash
source /home/cocoa/blood-audit/scripts/common.sh
show_hdr "SUITE 02: Blood std.json vs simdjson v5.4.1 (haswell / icelake / zero-copy) & yyjson 0.13.0"
show_sys
show_isa blood-json-v3-thin blood-json-native-thin simdjson-v3-haswell-only simdjson-native-icelake simdjson-native-zerocopy yyjson-native
run_cmd "$BIN/simdjson-v3-haswell-only info && $BIN/simdjson-native-icelake info && $BIN/simdjson-native-zerocopy info"

for pair in "twitter.json:80:twitter" "citm_catalog.json:30:citm" "gsoc-2018.json:20:gsoc" "canada.json:20:canada"; do
  f=$(echo "$pair" | cut -d: -f1)
  it=$(echo "$pair" | cut -d: -f2)
  tag=$(echo "$pair" | cut -d: -f3)
  show_hdr "2. Stream JSON (WITH full FNV-1a key_hash + str_hash parity): $f x $it"
  run_cmd "taskset -c 2 $BIN/bbench --runs 10 --warmup 3 --order abba --verify --json $REC/02_json_stream_${tag}.json \
    -n blood-pull-v3   '$BIN/blood-json-v3-thin pull $DATA/json/$f $it' \
    -n blood-pull-nat  '$BIN/blood-json-native-thin pull $DATA/json/$f $it' \
    -n sj-haswell      '$BIN/simdjson-v3-haswell-only ondemand-reuse $DATA/json/$f $it' \
    -n sj-icelake      '$BIN/simdjson-native-icelake ondemand-reuse $DATA/json/$f $it' \
    -n sj-icelake-zc   '$BIN/simdjson-native-zerocopy ondemand-reuse-zc $DATA/json/$f $it' \
    -n yyjson-dom      '$BIN/yyjson-native dom-pool $DATA/json/$f $it'"
done

show_hdr "2e. Real-world Typed Struct Decode: twitter.json x 80 (Blood @derive vs yyjson)"
run_cmd "taskset -c 2 $BIN/bbench --runs 10 --warmup 3 --order abba --verify --json $REC/02_json_typed_twitter.json \
  -n blood-typed-v3  '$BIN/blood-json-v3-thin typed-twitter $DATA/json/twitter.json 80' \
  -n blood-typed-nat '$BIN/blood-json-native-thin typed-twitter $DATA/json/twitter.json 80' \
  -n yyjson-pool-nat '$BIN/yyjson-native typed-twitter-pool $DATA/json/twitter.json 80'"
