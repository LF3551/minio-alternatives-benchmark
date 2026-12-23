"""Write objects, record every key the store acknowledged, SIGKILL the container mid-write,
start it again and check that each acknowledged object is still there with the same bytes.
Usage: python scripts/crash.py <store>   (store already up, AWS_* variables from scripts/env.sh)"""
import hashlib, os, subprocess, sys, threading, time
import boto3
from botocore.config import Config

store = sys.argv[1]
s3 = boto3.client("s3", endpoint_url=os.environ["AWS_ENDPOINT_URL"],
                  config=Config(retries={"max_attempts": 1}, connect_timeout=2, read_timeout=5,
                                s3={"addressing_style": "path"}))
bucket = "crash-test"
s3.create_bucket(Bucket=bucket)
acked, lock, stop = {}, threading.Lock(), threading.Event()

def writer(n):
    i = 0
    while not stop.is_set():
        body = os.urandom(64 * 1024); key = f"w{n}/{i:06d}"; i += 1
        try:
            s3.put_object(Bucket=bucket, Key=key, Body=body)
        except Exception:
            continue
        with lock:
            acked[key] = hashlib.md5(body).hexdigest()

threads = [threading.Thread(target=writer, args=(n,), daemon=True) for n in range(8)]
[t.start() for t in threads]
time.sleep(8)
subprocess.run(["docker", "kill", "-s", "KILL", "s3"], capture_output=True)
stop.set(); time.sleep(1)
with lock:
    snapshot = dict(acked)
t0 = time.time()
subprocess.run(["docker", "start", "s3"], capture_output=True)
while True:
    try:
        s3.list_buckets(); break
    except Exception:
        time.sleep(0.25)
        if time.time() - t0 > 120: sys.exit(f"{store}: did not come back in 120 s")
back = time.time() - t0
missing = corrupt = 0
for key, md5 in snapshot.items():
    try:
        got = s3.get_object(Bucket=bucket, Key=key)["Body"].read()
        if hashlib.md5(got).hexdigest() != md5: corrupt += 1
    except Exception:
        missing += 1
print(f"{store}: acknowledged {len(snapshot)}, missing {missing}, corrupt {corrupt}, back after {back:.1f} s")
