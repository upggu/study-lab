#!/bin/bash
# Prepare the two roles used by the host CLI photo lab.
set -eu
if [[ ${AWS_ENDPOINT_URL:-} != https://127.0.0.1:9297 ]]; then
  echo '현재 터미널에서 로컬 AWS Emulator 연결 설정을 먼저 적용하세요.' >&2
  exit 1
fi
account=$(aws sts get-caller-identity --query Account --output text)
trust='{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"AWS":"arn:aws:iam::'$account':root"},"Action":"sts:AssumeRole"}]}'
prepare_role() {
  local role=$1 action=$2 error
  if ! error=$(aws iam create-role --role-name "$role" --assume-role-policy-document "$trust" 2>&1); then
    case "$error" in
      *'(EntityAlreadyExists)'*) ;;
      *) echo "$error" >&2; return 1 ;;
    esac
  fi
  local policy='{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":"'$action'","Resource":"arn:aws:s3:::study-photos/originals/hill.svg"}]}'
  aws iam put-role-policy --role-name "$role" --policy-name PhotoAccess --policy-document "$policy"
}
prepare_role PhotoReader s3:GetObject
prepare_role PhotoWriter s3:PutObject
