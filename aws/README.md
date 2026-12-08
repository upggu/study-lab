# AWS CLI로 사진 한 장 따라가기

**AWS CLI v2 준비 → AWS Emulator 연결 → CLI로 첫 요청** 순서로 진행한다. 호스트에 AWS CLI v2를 준비하고 이 폴더에서 시작한다. AWS 계정이나 실제 계정 키는 필요 없다.

실습에 쓸 터미널 탭을 하나 열고, 내려받은 파일을 보관할 임시 폴더를 만든다. 이후 CLI 명령은 이 탭에서 실행한다.

```sh
LAB_OUTPUT=$(mktemp -d)
for aws_var in $(env | sed -n 's/^\(AWS_[[:alnum:]_]*\)=.*/\1/p'); do
  unset "$aws_var"
done
```

## macOS에서 시작하기

Docker 엔진을 시작한 뒤 실행한다.

```sh
docker build -t study-aws:1.0.1109 .
docker run -d --rm --name study-aws --memory=2g \
  -e EMULATOR_TELEMETRY=off \
  -e EMULATOR_BIND_ADDRESS=0.0.0.0 \
  -p 127.0.0.1:9297:9297 study-aws:1.0.1109
dir="$LAB_OUTPUT"
docker cp study-aws:/home/learner/.aws/emulator/9297/ca.pem "$dir/ca.pem"
docker cp study-aws:/home/learner/.aws/emulator/9297/emulator_credentials "$dir/emulator_credentials"
export AWS_CONFIG_FILE=/dev/null AWS_CA_BUNDLE="$dir/ca.pem" AWS_REGION=us-east-1
```

## Ubuntu에서 시작하기

[공식 Linux 설치 안내](https://docs.aws.amazon.com/emulator/latest/userguide/getting-started-linux.html)에 따라 아키텍처에 맞는 1.0.1109 버전의 deb 패키지를 설치한다. 에뮬레이터를 실행할 사용자로 `mkdir -p ~/.aws/emulator`를 실행하고 `~/.aws/emulator/config.toml`에 텔레메트리 설정을 저장한다. 기존 `[telemetry]` 절이 있으면 해당 값만 바꾼다.

```toml
[telemetry]
enabled = false
```

별도 터미널에서 `aws-emulator`를 실행해 둔다. CLI 탭에서는 에뮬레이터가 이번 실행에 생성한 기본 프로필로 리전과 CA 경로를 읽는다.

```sh
dir="$HOME/.aws/emulator/9297"
export AWS_CONFIG_FILE="$dir/config"
```

## CLI로 직접 연결하기

실습 스크립트가 로컬 주소를 확인할 수 있게 두 환경 모두 엔드포인트를 명시한다. [공식 SDK 연결 안내](https://docs.aws.amazon.com/emulator/latest/userguide/point-sdk-to-emulator.html)

```sh
export AWS_SHARED_CREDENTIALS_FILE="$dir/emulator_credentials"
export AWS_ENDPOINT_URL=https://127.0.0.1:9297 AWS_DISABLE_HOST_PREFIX_INJECTION=true
export AWS_EC2_METADATA_DISABLED=true AWS_PAGER="" NO_PROXY=127.0.0.1
```

STS(Security Token Service)는 임시 자격증명을 발급하는 AWS 보안 토큰 서비스다. 다음 명령이 `arn:aws:iam::000000000000:user/emulator`를 출력하면 로컬 STS가 현재 자격증명을 확인한 것이다.

```sh
aws sts get-caller-identity --query Arn --output text
```

## 사진·역할 실습 이어가기

같은 터미널의 `study-lab/aws`에서 실행한다.

```sh
aws s3api create-bucket --bucket study-photos
aws s3api put-object --bucket study-photos --key originals/hill.svg --body photo.svg
aws s3api get-object --bucket study-photos --key originals/hill.svg "$LAB_OUTPUT/photo.svg"
cmp photo.svg "$LAB_OUTPUT/photo.svg" && echo '원본과 일치'
./prepare-roles.sh
./as-role.sh PhotoReader s3api get-object --bucket study-photos --key originals/hill.svg "$LAB_OUTPUT/read.svg"
./as-role.sh PhotoWriter s3api get-object --bucket study-photos --key originals/hill.svg "$LAB_OUTPUT/read.svg"
```

마지막 요청의 예상 결과는 `AccessDenied`다. CLI 탭에서 아래 임시 파일을 정리한 뒤 탭을 닫는다.

```sh
rm -f "${LAB_OUTPUT:?}/photo.svg" "$LAB_OUTPUT/read.svg" "$LAB_OUTPUT/ca.pem" "$LAB_OUTPUT/emulator_credentials"
rmdir "$LAB_OUTPUT"
```

Ubuntu는 에뮬레이터 터미널에서 `Ctrl+C`, macOS는 원래 터미널에서 `docker stop study-aws`로 종료한다. 종료하면 메모리의 버킷과 역할이 사라진다.

기존 Python SDK 예제는 같은 컨테이너에서 `docker exec study-aws python lab.py endpoint`, `object`, `roles` 순으로 실행할 수 있다(마지막 인자를 교체한다).

[공식 Docker 안내](https://docs.aws.amazon.com/emulator/latest/userguide/getting-started-docker.html) · [권한 평가의 한계](https://docs.aws.amazon.com/emulator/latest/userguide/security.html)
