#!/bin/bash
# Run the host CLI with this emulator's credentials and certificate.
set -eu
cd "$(dirname "$0")"
case "$(aws --version)" in
  aws-cli/2.*) ;;
  *) echo 'AWS CLI v2가 필요합니다.' >&2; exit 1 ;;
esac
umask 077
session_dir=$(mktemp -d)
trap 'rm -rf -- "$session_dir"' EXIT
case "${1:-docker}" in
  native)
    runtime_dir="$HOME/.aws/emulator/9297"
    cp "$runtime_dir/ca.pem" "$session_dir/ca.pem"
    cp "$runtime_dir/emulator_credentials" "$session_dir/credentials"
    ;;
  docker)
    runtime_dir=/home/learner/.aws/emulator/9297
    docker cp "study-aws:$runtime_dir/ca.pem" "$session_dir/ca.pem"
    docker cp "study-aws:$runtime_dir/emulator_credentials" "$session_dir/credentials"
    ;;
  *) echo '사용법: ./lab-shell.sh [native|docker]' >&2; exit 2 ;;
esac
touch "$session_dir/config"
endpoint=https://127.0.0.1:9297
curl --noproxy '*' -fsS --cacert "$session_dir/ca.pem" "$endpoint/__admin/health" >/dev/null
echo '로컬 AWS 실습 셸입니다. 마치려면 exit를 입력하세요.'
env -i PATH="$PATH" HOME="$HOME" TERM="${TERM:-dumb}" PS1='(study-aws) $ ' \
  NO_PROXY=127.0.0.1 AWS_ENDPOINT_URL="$endpoint" AWS_REGION=us-east-1 \
  AWS_CONFIG_FILE="$session_dir/config" AWS_SHARED_CREDENTIALS_FILE="$session_dir/credentials" \
  AWS_CA_BUNDLE="$session_dir/ca.pem" AWS_EC2_METADATA_DISABLED=true AWS_PAGER='' \
  AWS_DISABLE_HOST_PREFIX_INJECTION=true LAB_OUTPUT="$session_dir" HISTFILE=/dev/null \
  /bin/bash --noprofile --norc
