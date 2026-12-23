# source me: scripts/env.sh <store>   -> AWS CLI variables for that store
set -a; . "$(dirname "${BASH_SOURCE[0]:-$0}")/../.env"; set +a
if [ "${1:-}" = garage ]; then
  export AWS_ACCESS_KEY_ID=$GARAGE_ACCESS_KEY AWS_SECRET_ACCESS_KEY=$GARAGE_SECRET_KEY
else
  export AWS_ACCESS_KEY_ID=$S3_ACCESS_KEY AWS_SECRET_ACCESS_KEY=$S3_SECRET_KEY
fi
export AWS_DEFAULT_REGION=us-east-1 AWS_ENDPOINT_URL=http://localhost:9000 AWS_PAGER="" AWS_EC2_METADATA_DISABLED=true
