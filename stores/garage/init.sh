#!/usr/bin/env bash
# Garage starts empty: no layout, no key, no bucket. This is the part a MinIO compose file never needed.
set -euo pipefail
cd "$(dirname "$0")/../.."; set -a; . ./.env; set +a
g() { docker exec s3 /garage "$@"; }
node=$(g status | grep -oE '^[0-9a-f]{16}' | head -1)
g layout assign -z dc1 -c 20G "$node"
g layout apply --version 1
g key import --yes -n bench "$GARAGE_ACCESS_KEY" "$GARAGE_SECRET_KEY"
g key allow --create-bucket "$GARAGE_ACCESS_KEY"
