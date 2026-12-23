#!/usr/bin/env bash
# Usage: scripts/compat.sh <store>   (the store must already be up)
# The same S3 calls against every store, through the AWS CLI. Prints one line per feature.
set -uo pipefail
cd "$(dirname "$0")/.."; store=$1; . scripts/env.sh "$store"
W=$(mktemp -d); B=compat-$RANDOM; E=$AWS_ENDPOINT_URL
row() { printf '%-28s %s\n' "$1" "$2"; }
# run a command, PASS on success, otherwise FAIL plus the S3 error code
t() { local name=$1; shift; local out; if out=$("$@" 2>&1); then row "$name" PASS; else
  row "$name" "FAIL ($(echo "$out" | grep -oE '\((NotImplemented|[A-Za-z]+)\)' | head -1 | tr -d '()' || true))"; fi; }
head -c 1024 /dev/urandom > $W/small; head -c $((64*1024*1024)) /dev/urandom > $W/big
t "create bucket"            aws s3api create-bucket --bucket $B
t "put + get object"         bash -c "aws s3api put-object --bucket $B --key small --body $W/small >/dev/null && aws s3api get-object --bucket $B --key small $W/small.out >/dev/null && cmp $W/small $W/small.out"
t "multipart upload 64 MiB"  bash -c "aws s3 cp --quiet $W/big s3://$B/big && aws s3 cp --quiet s3://$B/big $W/big.out && cmp $W/big $W/big.out"
t "range GET"                bash -c "aws s3api get-object --bucket $B --key big --range bytes=1000-1999 $W/range >/dev/null && [ \$(wc -c < $W/range) -eq 1000 ]"
t "presigned URL"            bash -c "curl -sf -o $W/pre \"\$(aws s3 presign s3://$B/small --expires-in 60)\" && cmp $W/small $W/pre"
t "user metadata"            bash -c "aws s3api put-object --bucket $B --key meta --body $W/small --metadata team=shop >/dev/null && aws s3api head-object --bucket $B --key meta | grep -q '\"team\": \"shop\"'"
t "copy object"              aws s3api copy-object --bucket $B --key copy --copy-source $B/small
t "list with delimiter"      bash -c "aws s3api put-object --bucket $B --key dir/a --body $W/small >/dev/null && aws s3api list-objects-v2 --bucket $B --delimiter / | grep -q '\"Prefix\": \"dir/\"'"
t "batch delete"             aws s3api delete-objects --bucket $B --delete 'Objects=[{Key=copy},{Key=meta}]'
t "object tagging"           bash -c "aws s3api put-object-tagging --bucket $B --key small --tagging 'TagSet=[{Key=env,Value=prod}]' && aws s3api get-object-tagging --bucket $B --key small | grep -q prod"
t "SHA-256 checksum"         bash -c "aws s3api put-object --bucket $B --key sum --body $W/small --checksum-algorithm SHA256 >/dev/null && aws s3api head-object --bucket $B --key sum --checksum-mode ENABLED | grep -q ChecksumSHA256"
t "conditional PUT"          bash -c "! aws s3api put-object --bucket $B --key small --body $W/small --if-none-match '*' >/dev/null 2>&1"
t "SSE-S3 header"            bash -c "aws s3api put-object --bucket $B --key enc --body $W/small --server-side-encryption AES256 >/dev/null && aws s3api head-object --bucket $B --key enc | grep -q AES256"
t "versioning"               bash -c "aws s3api put-bucket-versioning --bucket $B --versioning-configuration Status=Enabled && aws s3api put-object --bucket $B --key v --body $W/small >/dev/null && aws s3api put-object --bucket $B --key v --body $W/small >/dev/null && [ \$(aws s3api list-object-versions --bucket $B --prefix v --query 'length(Versions)') -eq 2 ]"
t "lifecycle rule"           bash -c "aws s3api put-bucket-lifecycle-configuration --bucket $B --lifecycle-configuration '{\"Rules\":[{\"ID\":\"tmp\",\"Status\":\"Enabled\",\"Filter\":{\"Prefix\":\"tmp/\"},\"Expiration\":{\"Days\":7}}]}' && aws s3api get-bucket-lifecycle-configuration --bucket $B | grep -q tmp"
t "CORS rule"                bash -c "aws s3api put-bucket-cors --bucket $B --cors-configuration '{\"CORSRules\":[{\"AllowedMethods\":[\"GET\"],\"AllowedOrigins\":[\"https://example.com\"]}]}' && aws s3api get-bucket-cors --bucket $B | grep -q example.com"
t "public-read bucket policy" bash -c "aws s3api put-bucket-policy --bucket $B --policy '{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"s3:GetObject\",\"Resource\":\"arn:aws:s3:::$B/*\"}]}' && curl -sf -o $W/anon $E/$B/small && cmp $W/small $W/anon"
t "event notification config" aws s3api put-bucket-notification-configuration --bucket $B --notification-configuration '{}'
L=lock-$RANDOM
t "object lock (WORM)"       bash -c "aws s3api create-bucket --bucket $L --object-lock-enabled-for-bucket >/dev/null && aws s3api put-object --bucket $L --key w --body $W/small >/dev/null && aws s3api put-object-retention --bucket $L --key w --retention 'Mode=GOVERNANCE,RetainUntilDate=2030-01-01T00:00:00Z'"
rm -rf $W
