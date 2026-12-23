#!/usr/bin/env bash
# Usage: scripts/migrate.sh [store ...]
# Copies one bucket (2,000 x 4 KiB + 8 x 32 MiB = 264 MiB) from a running MinIO to each store with rclone,
# then compares every object by checksum.
set -uo pipefail
cd "$(dirname "$0")/.."; mkdir -p results work/seed; set -a; . ./.env; set +a
if [ ! -f work/seed/.done ]; then
  for i in $(seq -w 1 2000); do head -c 4096 /dev/urandom > work/seed/small-$i.bin; done
  for i in $(seq 1 8); do head -c $((32*1024*1024)) /dev/urandom > work/seed/large-$i.bin; done; touch work/seed/.done
fi
docker rm -f src >/dev/null 2>&1; docker network create s3bench >/dev/null 2>&1
docker run -d --name src --network s3bench -p 9100:9000 -e MINIO_ROOT_USER=$S3_ACCESS_KEY -e MINIO_ROOT_PASSWORD=$S3_SECRET_KEY \
  pgsty/silo:RELEASE.2026-12-16T00-00-00Z server /data >/dev/null
export RCLONE_CONFIG_SRC_TYPE=s3 RCLONE_CONFIG_SRC_PROVIDER=Minio RCLONE_CONFIG_SRC_ENDPOINT=http://localhost:9100 \
  RCLONE_CONFIG_SRC_ACCESS_KEY_ID=$S3_ACCESS_KEY RCLONE_CONFIG_SRC_SECRET_ACCESS_KEY=$S3_SECRET_KEY RCLONE_CONFIG_SRC_REGION=us-east-1
sleep 4; rclone mkdir src:assets; rclone copy --exclude .done --transfers 16 work/seed src:assets
echo "source: $(rclone size src:assets | tr '\n' ' ')"
for s in ${*:-rustfs garage seaweedfs versitygw}; do
  docker compose --env-file .env -p s3bench -f compose/$s.yml up -d >/dev/null 2>&1
  . scripts/env.sh $s; [ $s = garage ] && { sleep 2; stores/garage/init.sh >/dev/null; }
  for i in $(seq 1 60); do aws s3api list-buckets >/dev/null 2>&1 && break; sleep 0.5; done
  export RCLONE_CONFIG_DST_TYPE=s3 RCLONE_CONFIG_DST_PROVIDER=Other RCLONE_CONFIG_DST_ENDPOINT=http://localhost:9000 \
    RCLONE_CONFIG_DST_ACCESS_KEY_ID=$AWS_ACCESS_KEY_ID RCLONE_CONFIG_DST_SECRET_ACCESS_KEY=$AWS_SECRET_ACCESS_KEY RCLONE_CONFIG_DST_REGION=us-east-1
  rclone mkdir dst:assets
  t0=$(python3 -c 'import time; print(time.time())')
  rclone sync --transfers 16 --checkers 16 src:assets dst:assets 2> work/rclone-$s.log; rc=$?
  t1=$(python3 -c 'import time; print(time.time())')
  chk=$(rclone check --checkers 16 src:assets dst:assets 2>&1 | grep -E "differences found|matching files" | tr '\n' ' ')
  echo "$s: sync exit $rc in $(python3 -c "print(f'{$t1-$t0:.1f}')") s | $(rclone size dst:assets | head -1) | $chk" | tee -a results/migrate.txt
  docker compose --env-file .env -p s3bench -f compose/$s.yml down -v >/dev/null 2>&1
done
docker rm -f src >/dev/null 2>&1
