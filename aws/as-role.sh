#!/bin/bash
# Invoke a single AWS CLI command with an emulator role session.
set -eu
case "${AWS_ENDPOINT_URL:-}" in
  https://127.0.0.1:9297) ;;
  *) echo '현재 터미널에서 로컬 AWS Emulator 연결 설정을 먼저 적용하세요.' >&2; exit 1 ;;
esac
role=$1
shift
account=$(aws sts get-caller-identity --query Account --output text)
session=$(aws sts assume-role --role-arn "arn:aws:iam::$account:role/$role" \
  --role-session-name photo-lab --output text \
  --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]')
IFS=$'\t' read -r AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN <<< "$session"
export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
exec aws "$@"
