#!/usr/bin/env bash
set -euo pipefail
export AWS_PAGER=""
: "${BUCKET:?}" "${PROJECT:?}" "${EXPECTED_ACCOUNT:?}"
case "$BUCKET" in
  "$PROJECT-files-$EXPECTED_ACCOUNT"|"$PROJECT-backups-$EXPECTED_ACCOUNT") ;;
  *) echo 'Unexpected bucket name' >&2; exit 1 ;;
esac
[[ $(aws sts get-caller-identity --query Account --output text) == "$EXPECTED_ACCOUNT" ]]
owned=$(aws s3api list-buckets --query "Buckets[?Name=='$BUCKET'].Name | [0]" --output text)
if [[ "$owned" == None ]]; then
  aws s3api create-bucket --bucket "$BUCKET" --region us-east-1 >/dev/null
elif [[ "$owned" != "$BUCKET" ]]; then
  echo 'Unexpected bucket ownership check' >&2; exit 1
fi
aws s3api head-bucket --bucket "$BUCKET" --expected-bucket-owner "$EXPECTED_ACCOUNT"
aws s3api put-bucket-tagging --bucket "$BUCKET" --expected-bucket-owner "$EXPECTED_ACCOUNT" --tagging "TagSet=[{Key=Project,Value=$PROJECT},{Key=Course,Value=CSS4003}]"
printf 'Verified and tagged %s\n' "$BUCKET"
