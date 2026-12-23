# MinIO alternatives benchmark

The same tests against five S3-compatible stores, each running as a single container with the same limits (4 CPUs, 3 GiB):

- `pgsty/silo` (maintained MinIO fork)
- RustFS
- Garage
- SeaweedFS
- VersityGW

Written for the article [MinIO Alternatives: I Swapped One Line in docker-compose Five Times](https://www.alekseialeinikov.com/en/blog/topics/devops/minio-alternatives-rustfs-garage-seaweedfs)
([Deutsch](https://www.alekseialeinikov.com/de/blog/topics/devops/minio-alternativen-rustfs-garage-seaweedfs-vergleich)).

## Requirements

Docker, the AWS CLI, rclone, Python 3 with `boto3` (for the crash test).

```bash
cp .env.example .env
python3 -m venv work/venv && work/venv/bin/pip install boto3
```

The credentials in `.env.example` are throwaway values for a local bench.

## Tests

| Script | What it does |
|---|---|
| `scripts/dropin.sh` | Replaces only the `image:` line of `compose/original.yml` and reports what still starts |
| `scripts/up.sh <store>` | Starts one store from `compose/<store>.yml` and waits for S3 |
| `scripts/compat.sh <store>` | 19 S3 operations through the AWS CLI, PASS or FAIL per line |
| `scripts/bench.sh [store ...]` | `warp` PUT and GET with 4 KiB and 32 MiB objects, 30 s each |
| `scripts/bench-mid.sh [store ...]` | `warp` PUT and GET with 1 MiB objects, 8 clients, 30 s each |
| `scripts/mem.sh [store ...]` | Memory idle and under write load, disk use of a fixed 264 MiB data set |
| `scripts/crash.sh [store ...]` | Writes, `SIGKILL`, restart, verifies every acknowledged object |
| `scripts/migrate.sh [store ...]` | `rclone sync` of one bucket from a running MinIO fork, then `rclone check` |

Stores: `minio-fork`, `rustfs`, `garage`, `seaweedfs`, `versitygw`. Results are written to `results/`.

## Limits

One machine, one node per store, a virtual disk, client and server on the same host. The numbers compare the stores with each other under identical conditions; they do not predict throughput on other hardware. Clusters, power loss and long runs are not covered.
