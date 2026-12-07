# Keycloak lab

Keycloak·PostgreSQL·앱 A/B·API를 Compose project 하나에서 실행한다. **우리 realm의 설정은 전부
`realm/study/<단계>.yaml`에 있고 [keycloak-config-cli](https://github.com/adorsys/keycloak-config-cli)가 적용한다.**
같은 Keycloak의 `partner-idp` realm은 외부 IdP 운영팀의 대역이고,
우리는 그쪽이 준 값만 파일에 넣는다.

학습 본문은 사이트의 [Keycloak 실습 덱](https://study.upggu.com/keycloak-lab/)이다. 이 README는 명령과
파일 구조의 정본이다.

## 시작

```bash
git clone https://github.com/upggu/study-lab.git
cd study-lab/keycloak
./lab.sh up            # CA·secret 생성, postgres·keycloak 기동
./lab.sh apply base    # realm/study/base.yaml 적용: study realm과 local-user
./lab.sh verify base
```

runtime 준비(Colima 또는 Docker Engine, Compose·buildx plugin)와 브라우저 설정(hosts·프록시 예외·CA)은
[실습 환경 준비](https://study.upggu.com/keycloak-lab/lab-setup/)와 lab-environment 덱을 따른다.

회사 프록시 뒤에서 image build(`apt-get`, `npm ci`)가 TLS 재서명 proxy를 거친다면 CA PEM 경로를 넘긴다.
pull은 Docker daemon의 proxy 설정을, build는 shell의 `HTTP_PROXY`·`HTTPS_PROXY`·`NO_PROXY`를 build arg로 받는다.

```bash
export CORP_CA_FILE=/path/to/corporate-proxy-ca.crt
./lab.sh up
```

## 단계

각 단계는 **파일 diff → apply → verify** 순서다. 파일은 누적형이라 `diff`가 그 단계의 증분이다.

```bash
diff realm/study/base.yaml realm/study/app-a.yaml
./lab.sh apply app-a  && ./lab.sh verify app-a
./lab.sh apply app-b  && ./lab.sh verify sso
./lab.sh apply api    && ./lab.sh verify api
./lab.sh apply broker && ./lab.sh verify broker
./lab.sh apply groups && ./lab.sh verify groups
```

| 단계 | 파일이 추가하는 것 | 새로 뜨는 service | verify가 확인하는 것 |
|---|---|---|---|
| `base` | `study` realm, `local-user` | - | discovery issuer |
| `app-a` | confidential client `app-a` (Code + PKCE S256, callback 하나) | app-a | local-user 로그인, 오답 거부 |
| `app-b` | client `app-b` | app-b | 앱 A 로그인 뒤 앱 B 무비밀번호 로그인 |
| `api` | realm role, local-user의 role, bearer-only `lab-api`, audience mapper | api | 무토큰 401, user 200, admin 403 |
| `broker` | `partner-idp` realm과 identity provider | - | carol·dave 외부 로그인, API 403/403, 외부 비밀번호 오답 거부 |
| `groups` | claim→group mapper, group의 role 상속, `study-groups` protocol mapper | - | carol의 두 group과 200/200, dave의 한 group과 200/403 |

`apply`는 `docker compose run --rm config`로 keycloak-config-cli를 실행한다. 로그에 생성·갱신·삭제한 객체가
한 줄씩 남는다. 명시한 컬렉션 안에서 빠진 관리 객체는 삭제하지만, 컬렉션 필드 자체를 생략하면 기존 값을 유지한다.
따라서 단계 파일은 아직 쓰지 않는 `clients`·`roles`·`groups`·`identityProviders`·`identityProviderMappers`·`components`도
빈 `[]`나 `{}`로 명시한다. 순서를 건너뛰면 거부하고, 앞 단계 재적용은 뒤 객체를 지우므로 `--rewind`가 필요하다.
`broker`와 `groups`는 상대 등록부인 `realm/partner-idp.yaml`도 함께 적용한다. `groups`에서는 외부 `groups`
claim을 우리 group으로 바꾸고, 그 group의 role을 상속한 뒤 우리 access token에 role과 group을 내보낸다.

| 상대 claim 값 | 우리 group | 상속 role | 사용자 |
|---|---|---|---|
| `/partner-users` | `/app-users` | `app-user` | carol·dave |
| `/partner-admins` | `/api-admins` | `api-admin` | carol |

`broker`는 외부 인증만 연결하므로 carol·dave에게 아직 API role이 없다. `groups`가 처음으로 claim→group
매핑과 role 상속을 추가한다. 외부 계정을 `study`의 `users`에 미리 선언하지 않아 첫 로그인 시 계정 연결 충돌을
피하고, 두 계정의 비밀번호는 상대 realm에만 둔다.

검사는 현재 단계의 기대값을 사용한다. `verify broker`는 API 403/403을 기대하므로 `groups` 적용 뒤에는
`verify groups`로 권한과 claim을 검사한다. 기존 구조의 환경을 바꾸는 절차는 아래의 개편 이전 환경 전환을 따른다.

`identityProviderMappers`의 `syncMode: FORCE`는 새 외부 로그인 때 claim을 다시 평가한다. 파일을 적용해도
이미 발급된 token은 바뀌지 않는다. 검사 스크립트는 매번 새 로그인으로 확인하며 별도의 동기화 명령은 없다.
학습 본문은 [외부 IdP 연동](https://study.upggu.com/keycloak-lab/broker-login-lab/)과
[외부 Group 권한](https://study.upggu.com/keycloak-lab/broker-groups-lab/)을 따른다.

장애 상태 자동 검사는 `verify groups-no-admin`(admin group 조건 불일치),
`verify groups-no-role`(admin group의 role 제거), `verify groups-no-claim`(groups 출력 중지)을 쓴다.
원본 파일 복원·재적용 뒤에는 다시 `verify groups`가 통과해야 한다.

## 파일 구조

```text
lab.sh                 up · apply · verify · status · down · reset
compose.yaml           postgres · keycloak · app-a · app-b · api, 도구 config(config-cli) · check
realm/study/*.yaml     우리 realm의 선언 (누적형 단계 파일)
realm/partner-idp.yaml 상대 IdP 등록부의 대역 (우리 Keycloak이 relying party로 등록된 모습)
app/                   server.mjs(앱 A/B) · api.mjs(API) · Dockerfile
checks/                login-check.mjs(verify)
tools/                 prepare-state.sh(CA·secret) · compose.sh · keycloak/config-cli entrypoint · common.sh
.state/                Git 제외: secrets/ web-ca/ build/ stage (tools/는 macOS Compose binary)
```

realm 파일의 `$(file:UTF-8:/run/secrets/<이름>)`은 config-cli 변수 치환이다. 같은 이름의 secret이
`.state/secrets/`에 있고 `compose.yaml`이 필요한 service에 mount한다. 치환은 YAML 해석 전에 파일 전체 텍스트에
적용되므로 주석에도 이 표기를 쓰지 않는다.

## 브라우저

| 화면 | 주소 | 계정 (비밀번호 파일은 `.state/secrets/`) |
|---|---|---|
| Admin Console | `https://keycloak.keycloak.test:30080/admin/` | `lab-admin` (`keycloak-admin-password`) |
| Account Console | `https://keycloak.keycloak.test:30080/realms/study/account/` | `local-user`; `broker`부터 Partner SSO로 `carol`·`dave` |
| 앱 A / 앱 B | `https://app-a.keycloak.test:30081/`, `https://app-b.keycloak.test:30082/` | `local-user`; `broker`부터 Partner SSO로 `carol`·`dave` |

hosts 항목 `127.0.0.1 keycloak.keycloak.test app-a.keycloak.test app-b.keycloak.test`, 브라우저 프록시 예외
`*.keycloak.test`, 선택으로 web CA `.state/web-ca/ca.crt`(nickname `keycloak-lab-web-ca`) 등록이 필요하다.
앱과 API가 신뢰하는 issuer는 항상 `https://keycloak.keycloak.test:30080/realms/study`다.
상대 realm의 issuer는 Keycloak의 identity provider 설정에만 들어간다.

## 중단·재개·초기화

```bash
./lab.sh down                                  # container·network만 내림. volume·.state·stage 보존
./lab.sh up                                    # 기록된 stage의 service를 다시 띄움. 설정 재적용 없음
./lab.sh reset                                 # 삭제 대상만 출력
./lab.sh reset --confirm DELETE-keycloak-lab   # container·network·DB volume·.state의 CA·secret·stage 삭제
```

`.state/`만 지우면 volume 안의 DB 비밀번호와 어긋나 기동이 실패한다. 반드시 `reset`을 쓴다. reset은 image와
build cache, 다른 Docker project를 건드리지 않는다. web CA를 브라우저에 등록했다면 reset 뒤 다시 등록한다.

현재 DB volume은 `keycloak-lab-broker-db`다. `reset`은 이 volume과 출력한 현재 상태만 삭제하며,
이전 구조의 보관 volume은 자동 삭제하지 않는다. 이전 구조의 실행 기록은 Git 이력에서 확인한다.

## 개편 이전 환경 전환

이전 DB에서 identity provider를 삭제·재생성하면 기존 외부 사용자와 연결을 확인하는 페이지가 나타날 수 있다.
이를 자동 연결로 우회하지 않고 새 `keycloak-lab-broker-db`에서 현재 실습을 시작한다. 이전
`keycloak-lab-keycloak-db`와 다른 보관 volume, `.state`의 기존 secret은 그대로 둔다.

```bash
./lab.sh down
if [ -f .state/stage ]; then
  mv .state/stage ".state/stage.before-brokering-$(date +%Y%m%d-%H%M%S)"
fi
./lab.sh up
./lab.sh apply base && ./lab.sh verify base
# 위 단계 절의 app-a부터 groups까지 순서대로 실행
```

`--rewind`는 이전 단계의 선언을 되돌리는 명시적 동작이며 사용자 신원 연결까지 초기화하는 명령이 아니다.
특히 `base --rewind`는 identity provider 자체를 지우므로 기존 외부 사용자로 재연결할 때 확인 절차가 필요할 수 있다.
현재 실습을 완전히 초기화하려는 경우에만 `reset`의 삭제 대상을 확인한 뒤 명시적으로 실행한다.

## 더 읽기

- 결정과 고정 버전: [decisions.md](decisions.md)
- 실제 검증 결과와 미실행 범위: [verification.md](verification.md)
- 공통 환경 준비: [Docker Compose 실습 환경](https://study.upggu.com/lab-environment/docker-compose/),
  [로컬 HTTPS 실습을 브라우저로 보기](https://study.upggu.com/lab-environment/local-https-browser/)
