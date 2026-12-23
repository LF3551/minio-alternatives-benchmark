#!/usr/bin/env bash
cd "$(dirname "$0")/.."
for f in compose/*.yml; do docker compose --env-file .env -p s3bench -f "$f" down -v --remove-orphans >/dev/null 2>&1; done
exit 0
