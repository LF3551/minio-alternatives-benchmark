#!/usr/bin/env bash
# Usage: scripts/up.sh <minio-fork|rustfs|garage|seaweedfs|versitygw>
set -euo pipefail
cd "$(dirname "$0")/.."; store=$1
scripts/down.sh >/dev/null 2>&1 || true
start=$(python3 -c 'import time; print(time.time())')
docker compose --env-file .env -p s3bench -f "compose/$store.yml" up -d --quiet-pull 2>&1 | tail -1
. scripts/env.sh "$store"
[ "$store" = garage ] && { sleep 2; stores/garage/init.sh >/dev/null; }
for i in $(seq 1 120); do
  aws s3api list-buckets >/dev/null 2>&1 && break; sleep 0.5
done
python3 -c "import time; print(f'$store answered S3 after {time.time()-$start:.1f} s')"
