# AWS CLI로 사진 한 장 따라가기

**AWS CLI v2 준비 → AWS Emulator 연결 → CLI로 첫 요청** 순서로 진행한다. macOS 또는 Ubuntu 호스트에서 Docker와 AWS CLI v2를 준비하고 이 폴더에서 시작한다. AWS 계정이나 실제 계정 키는 필요 없다.

```sh
aws --version
docker build -t study-aws:1.0.1109 .
docker run -d --rm --name study-aws --memory=2g \
  -e EMULATOR_BIND_ADDRESS=0.0.0.0 \
  -p 127.0.0.1:9297:9297 study-aws:1.0.1109
./lab-shell.sh
```

셸은 로컬 HTTPS 상태를 확인하고 이번 컨테이너의 자격증명·CA를 사용한다. 시작 직후 파일 복사가 실패하면 잠시 뒤 다시 실행한다. 다음 명령은 열린 실습 셸에서 실행한다.

```sh
echo "$AWS_ENDPOINT_URL"
aws sts get-caller-identity --query Arn --output text
aws s3api create-bucket --bucket study-photos
aws s3api put-object --bucket study-photos --key originals/hill.svg --body photo.svg
aws s3api get-object --bucket study-photos --key originals/hill.svg "$LAB_OUTPUT/photo.svg"
cmp photo.svg "$LAB_OUTPUT/photo.svg" && echo '원본과 일치'
docker exec study-aws python lab.py prepare-roles
./as-role.sh PhotoReader s3api get-object --bucket study-photos --key originals/hill.svg "$LAB_OUTPUT/read.svg"
./as-role.sh PhotoWriter s3api get-object --bucket study-photos --key originals/hill.svg "$LAB_OUTPUT/read.svg"
```

마지막 요청의 예상 결과는 `AccessDenied`다. `exit`로 셸을 닫으면 임시 파일이 정리된다. 컨테이너가 실행 중이면 `./lab-shell.sh`로 다시 들어갈 수 있다. 원래 터미널에서 `docker stop study-aws`를 실행하면 컨테이너와 메모리의 버킷·역할이 사라진다. 새 실습은 `docker run`부터 시작한다.

기존 Python SDK 예제는 같은 컨테이너에서 `docker exec study-aws python lab.py endpoint`, `object`, `roles` 순으로 실행할 수 있다(마지막 인자를 교체한다).

[공식 Docker 안내](https://docs.aws.amazon.com/emulator/latest/userguide/getting-started-docker.html) · [권한 평가의 한계](https://docs.aws.amazon.com/emulator/latest/userguide/security.html)
