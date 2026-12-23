#!/usr/bin/env bash
# Change ONLY the image line of the original MinIO compose file and see what still works.
set -uo pipefail
cd "$(dirname "$0")/.."; mkdir -p work
for img in pgsty/silo:RELEASE.2026-12-16T00-00-00Z rustfs/rustfs:1.1.0 chrislusf/seaweedfs:4.59 versity/versitygw:v1.12.0 dxflrs/garage:v2.6.0; do
  scripts/down.sh; docker compose --env-file .env -p dropin -f work/dropin.yml down -v >/dev/null 2>&1
  sed "s|image: minio/minio|image: $img|" compose/original.yml > work/dropin.yml
  docker compose --env-file .env -p dropin -f work/dropin.yml up -d >/dev/null 2>&1
  . scripts/env.sh x; ok=no
  for i in $(seq 1 20); do aws s3api list-buckets >/dev/null 2>&1 && { ok=yes; break; }; sleep 0.5; done
  state=$(docker inspect -f '{{.State.Status}}' dropin-minio-1 2>/dev/null)
  console=$(curl -s -o /dev/null -m 3 -w '%{http_code}' http://localhost:9001/ || true)
  echo "$img | container: $state | S3 on :9000 with MINIO_ROOT_* credentials: $ok | console on :9001: HTTP $console"
  [ "$ok" = no ] && docker logs dropin-minio-1 2>&1 | grep -v '^I1223' | tail -2 | cut -c1-160 | sed 's/^/    /'
done
docker compose --env-file .env -p dropin -f work/dropin.yml down -v >/dev/null 2>&1
