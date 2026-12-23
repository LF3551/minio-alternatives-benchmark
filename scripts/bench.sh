#!/usr/bin/env bash
# Usage: scripts/bench.sh [store ...]
# Same load on every store, one store at a time, each limited to 4 CPUs and 3 GiB.
# Records start time and throughput (warp). Memory and disk use: scripts/mem.sh.
set -uo pipefail
cd "$(dirname "$0")/.."; mkdir -p results
stores=${*:-minio-fork rustfs garage seaweedfs versitygw}
DUR=${DUR:-30s}
for s in $stores; do
  out=results/bench-$s${ROUND:+-$ROUND}.txt; : > $out
  scripts/up.sh $s | tail -1 | tee -a $out
  . scripts/env.sh $s
  port=9000; [ $s = garage ] && port=3900
  sleep 5
  w() { docker run --rm --network s3bench minio/warp:v1.3.1 "$@" --host s3:$port --access-key $AWS_ACCESS_KEY_ID \
        --secret-key $AWS_SECRET_ACCESS_KEY --region us-east-1 --duration $DUR --no-color 2>&1; }
  for t in "small-put|put --obj.size 4KiB --concurrent 16" "small-get|get --obj.size 4KiB --objects 5000 --concurrent 16" \
           "large-put|put --obj.size 32MiB --concurrent 4" "large-get|get --obj.size 32MiB --objects 24 --concurrent 4"; do
    name=${t%%|*}; args=${t#*|}
    res=$(w $args)
    echo "$name: $(echo "$res" | grep -A2 -E '^Report: (PUT|GET)' | grep Average | tail -1 | sed 's/ \* Average: //') | $(echo "$res" | grep -A3 -E '^Report: (PUT|GET)' | grep -oE '50%: [0-9.]+m?s, 90%: [0-9.]+m?s, 99%: [0-9.]+m?s' | tail -1) | errors: $(echo "$res" | grep -ciE 'errors?:' )" | tee -a $out
  done
done
scripts/down.sh
