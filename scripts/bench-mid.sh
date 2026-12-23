#!/usr/bin/env bash
# Usage: scripts/bench-mid.sh [store ...]
# Mid-size objects: 1 MiB PUT and GET, 8 concurrent clients, 30 s each.
set -uo pipefail
cd "$(dirname "$0")/.."; mkdir -p results
for s in ${*:-minio-fork rustfs garage seaweedfs versitygw}; do
  scripts/up.sh $s >/dev/null; . scripts/env.sh $s; port=9000; [ $s = garage ] && port=3900; sleep 5
  for op in put "get --objects 500"; do
    res=$(docker run --rm --network s3bench minio/warp:v1.3.1 $op --obj.size 1MiB --concurrent 8 --host s3:$port \
      --access-key $AWS_ACCESS_KEY_ID --secret-key $AWS_SECRET_ACCESS_KEY --region us-east-1 --duration 30s --no-color 2>&1)
    echo "$s 1MiB ${op%% *}: $(echo "$res" | grep -A2 -E '^Report: (PUT|GET)' | grep Average | tail -1 | sed 's/ \* Average: //') | errors: $(echo "$res" | grep -ciE 'errors?:')" | tee -a results/bench-mid.txt
  done
done
scripts/down.sh
