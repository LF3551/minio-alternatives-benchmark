#!/usr/bin/env bash
# Usage: scripts/mem.sh [store ...]
# Memory as `docker stats` reports it (page cache excluded): idle, and the highest sample during a write load.
# Disk: what the volumes hold after the fixed 264 MiB data set (2,000 x 4 KiB + 8 x 32 MiB) is uploaded.
set -uo pipefail
cd "$(dirname "$0")/.."; mkdir -p results work/seed
if [ ! -f work/seed/.done ]; then
  for i in $(seq -w 1 2000); do head -c 4096 /dev/urandom > work/seed/small-$i.bin; done
  for i in $(seq 1 8); do head -c $((32*1024*1024)) /dev/urandom > work/seed/large-$i.bin; done; touch work/seed/.done
fi
m() { docker stats --no-stream --format '{{.MemUsage}}' s3 | awk '{print $1}'; }
for s in ${*:-minio-fork rustfs garage seaweedfs versitygw}; do
  scripts/up.sh $s >/dev/null; . scripts/env.sh $s; port=9000; [ $s = garage ] && port=3900
  sleep 30; idle=$(m)
  ( while :; do m; sleep 1; done ) > work/mem-$s.samples & sampler=$!
  for a in "--obj.size 4KiB --concurrent 16" "--obj.size 32MiB --concurrent 4"; do
    docker run --rm --network s3bench minio/warp:v1.3.1 put $a --host s3:$port --access-key $AWS_ACCESS_KEY_ID \
      --secret-key $AWS_SECRET_ACCESS_KEY --region us-east-1 --duration 20s --no-color >/dev/null 2>&1
  done
  kill $sampler 2>/dev/null; wait $sampler 2>/dev/null
  peak=$(python3 - work/mem-$s.samples <<'PY'
import sys,re
u={'KiB':1/1024,'MiB':1,'GiB':1024,'B':1/1048576}
v=[float(m.group(1))*u[m.group(2)] for m in (re.match(r'([\d.]+)(KiB|MiB|GiB|B)',l) for l in open(sys.argv[1])) if m]
print(f"{max(v):.0f}MiB")
PY
)
  scripts/up.sh $s >/dev/null; . scripts/env.sh $s
  aws s3api create-bucket --bucket assets >/dev/null; aws s3 cp --quiet --recursive --exclude .done work/seed s3://assets/
  sleep 5
  disk=$(for v in $(docker volume ls -q | grep '^s3bench_'); do docker run --rm -v $v:/d alpine du -sm /d | awk -v v=$v '{print v"="$1"MiB"}'; done | tr '\n' ' ')
  echo "$s: idle $idle | peak under write load $peak | 264 MiB data set on disk: $disk" | tee -a results/mem.txt
done
scripts/down.sh
