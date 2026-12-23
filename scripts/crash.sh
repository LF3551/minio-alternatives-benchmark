#!/usr/bin/env bash
# Usage: scripts/crash.sh [store ...]
set -uo pipefail
cd "$(dirname "$0")/.."; mkdir -p results
for s in ${*:-minio-fork rustfs garage seaweedfs versitygw}; do
  scripts/up.sh $s >/dev/null; . scripts/env.sh $s
  work/venv/bin/python scripts/crash.py $s | tee -a results/crash.txt
done
scripts/down.sh
