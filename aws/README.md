# AWS Emulator로 사진 한 장 따라가기

Docker를 실행한 뒤 이 폴더에서 시작한다. 첫 빌드는 AWS 공식 Linux 패키지(1.0.1109)와 Python SDK를 다운로드한다. 실습에서는 같은 컨테이너 안의 SDK와 에뮬레이터가 루프백으로 통신한다. AWS 계정이나 호스트의 AWS 설정은 필요 없다.

```sh
docker build -t study-aws:1.0.1109 .
docker run -d --rm --name study-aws --memory=2g study-aws:1.0.1109
docker exec study-aws python lab.py endpoint
docker exec study-aws python lab.py object
docker exec study-aws python lab.py roles
```

| 단계 | 관찰 |
|---|---|
| endpoint | 로컬 HTTPS 주소, 요청 리전, STS가 돌려준 호출자 ARN |
| object | photo.svg를 저장하고 내려받은 바이트가 원본과 일치 |
| roles | 같은 객체 읽기가 PhotoReader는 성공, PhotoWriter는 AccessDenied |

컨테이너 시작 직후 연결 오류가 나면 잠시 기다려 endpoint를 다시 실행한다. roles는 object로 사진을 저장한 뒤 실행한다. 각 단계는 반복할 수 있다. 같은 이름의 컨테이너가 이미 실행 중이면 기존 컨테이너에서 이어 간다.

```sh
docker stop study-aws
```

종료하면 메모리의 버킷·객체·역할과 컨테이너가 정리된다. 다시 시작하려면 run부터 실행한다. Docker 이미지는 다음 실습에 재사용한다.

[공식 Docker 안내](https://docs.aws.amazon.com/emulator/latest/userguide/getting-started-docker.html) · [권한 평가의 한계](https://docs.aws.amazon.com/emulator/latest/userguide/security.html)
