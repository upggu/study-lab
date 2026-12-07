# Keycloak 실습 환경 결정

계약 개편일: **2026-11-17**

이 문서는 구현이 임의로 바꾸지 않을 실습 환경 계약이다. 실제 실행 결과와 미검증 사항은 `verification.md`에 둔다.
현재 외부 신원 경로는 같은 서버의 `partner-idp` realm을 통한 identity brokering 하나다. 이전 구성은 Git 이력에서 본다.

## 설정 적용 방식

- **적용 도구는 keycloak-config-cli다.** 파일은 Keycloak realm export와 같은 형식이라 콘솔·Admin REST와 필드
  이름이 같고, state 파일이나 새 언어가 필요 없다. Terraform provider는 팀이 Terraform을 쓸 때의 대안으로 본문에서
  비교만 한다.
- **단계 파일은 누적형**이다(`realm/study/base.yaml` … `groups.yaml`). config-cli는 명시한 컬렉션 안에서 빠진
  관리 객체를 삭제한다. 컬렉션 필드 자체를 생략하면 기존 객체는 유지하므로 생략을 삭제로 해석하지 않는다.
- 아직 쓰지 않는 `clients`·`roles`·`groups`·`identityProviders`·`identityProviderMappers`·`components`는 빈 `[]`나
  `{}`로 명시한다. 이 선언이 앞 단계 `--rewind`에서 뒤 단계의 관리 객체를 제거하는 근거다.
  관리 범위는 [config-cli 6.5.1 MANAGED.md](https://github.com/adorsys/keycloak-config-cli/blob/v6.5.1/docs/MANAGED.md)를 따른다.
- `IMPORT_CACHE_ENABLED=false`: 파일 checksum이 같아도 매번 대조해 콘솔에서 바꾼 값을 되돌린다.
- `IMPORT_VARSUBSTITUTION_ENABLED=true`: secret은 `$(file:UTF-8:/run/secrets/<이름>)`으로 치환한다. 치환은 YAML
  해석 전 전체 텍스트에 적용되므로 주석에 이 표기를 쓰지 않는다. secret 파일은 **줄바꿈 없이** 생성한다.
- config-cli 관리자 비밀번호는 Spring `configtree`(`/run/config-cli/keycloak.password`)로 넘긴다. 환경 변수에
  secret을 두지 않는다.
- config-cli는 web CA를 PKCS12 truststore로 받아 HTTPS를 검증한다. 호스트 LibreSSL로는 Java가 읽는 trusted 속성을
  만들 수 없어 container entrypoint가 `keytool`로 만든다.
- `realmRoles`는 목록 그대로 맞춰지므로 사용자에 `default-roles-study`를 함께 적는다.
- 상대 IdP 대역은 같은 Keycloak의 `partner-idp` realm이다. 두 번째 Keycloak container는 8 GiB 계약을 넘긴다.
  `apply broker`와 `apply groups`는 `partner-idp.yaml` 뒤 해당 `study/<단계>.yaml`을 한 config-cli 실행에서 적용한다.
- 단계 순서는 `base → app-a → app-b → api → broker → groups`다. `broker`는 외부 인증 연결만,
  `groups`는 claim→group→role→claim 사슬을 다룬다.
- `groups`의 `identityProviderMappers`는 `oidc-advanced-group-idp-mapper`다. `/partner-users`는 `/app-users`,
  `/partner-admins`는 `/api-admins`로 매핑하고 group이 각각 `app-user`·`api-admin`을 상속시킨다.
- `broker`에는 `identityProviderMappers`가 없다. carol·dave는 외부 인증에 성공하지만 API 권한은 403/403이다.
  `groups`에서 처음 claim→group 매핑과 role 상속을 도입해 기존 직접 role이 그룹 권한 검사를 가리지 않게 한다.
- carol·dave는 `study`의 `users`에 선언하지 않는다. 첫 외부 로그인으로 연결된 사용자가 생성되게 하여 미리 만든
  로컬 사용자와의 충돌을 피한다. 비밀번호는 `partner-idp`에만 둔다.
- `verify broker`는 권한 부여 전의 403/403을 확인한다. `groups` 적용 뒤에는 `verify groups`를 실행한다.
  이전 구조에서 만든 환경은 아래 상태 보존 절과 README의 전환 절차에 따라 새 DB에서 시작한다.
- `syncMode: FORCE`로 새 외부 로그인 때 claim 조건을 다시 평가한다. `apply`만으로 기존 session이나 발급 token을
  다시 쓰지 않는다. 앱의 `study-groups` protocol mapper가 우리 group을 access token의 `groups` claim으로 내보낸다.
- stage는 `.state/stage`에 기록한다. 앞 단계 파일 적용은 `--rewind` 없이는 거부한다.

## 지원 범위

- **64-bit macOS + Colima의 Docker runtime**과 **64-bit Ubuntu 24.04 LTS + rootful Docker Engine**을 지원한다.
  Docker Desktop, rootless Docker, Windows/WSL은 기본 지원 범위가 아니다. CPU는 linux/amd64·linux/arm64.
- runtime 계약은 4 logical CPU, 8 GiB RAM. `lab.sh up`이 Docker가 보고하는 값을 확인한다.
- Compose project와 bridge 이름은 `keycloak-lab`, subnet `172.30.0.0/24`. kind·kubectl은 쓰지 않는다.
- Ubuntu에서 TLS 재서명 proxy를 지원한다. pull은 daemon `proxies`, build의 `apt-get`·`npm ci`는 shell proxy 변수를
  null build arg로 받고(미설정이면 생략), proxy CA는 `CORP_CA_FILE` → `.state/build/corporate-proxy-ca.crt` 복사본을
  BuildKit secret으로 모든 build에 mount한다. 완성 image에는 넣지 않는다. 그래서 `docker buildx`가 필요하다.
- Docker Engine에서 keycloak-config-cli(image 기본 사용자 `nobody` 65534)는 0600 secret을 읽지 못해
  `Could not bind properties to 'KeycloakConfigProperties'`로 실패한다. `lab.sh`가 `LAB_UID`·`LAB_GID`로 host
  uid/gid를 넘겨 `config` service를 host 사용자로 실행한다. Colima는 mount 권한을 느슨하게 보여 줘 macOS에서는
  드러나지 않았다. Keycloak(uid 1000)·앱(`node`, uid 1000)은 host 사용자가 uid 1000인 일반 Ubuntu에서 그대로 읽는다.
- macOS에 Compose plugin이 없으면 `tools/compose.sh`가 checksum을 고정한 공식 standalone binary 5.5.1을
  `.state/tools/`에 받는다.

## 이미지 고정

tag와 digest를 함께 쓴다. tag는 사람이 읽는 이름이고 digest가 내용을 고정한다.

| 용도 | 고정 입력 | 선택 근거 |
|---|---|---|
| Keycloak | `quay.io/keycloak/keycloak:26.5.5@sha256:a7b0cb7a43a1235a61872883414d3f1d9a3ceac9df6e5907bd12202778a6265c` | keycloak-config-cli 6.5.1이 이 버전으로 빌드됐다. 26.5.6·26.5.7도 있으나 적용 도구와 같은 patch를 쓴다 |
| keycloak-config-cli | `adorsys/keycloak-config-cli:6.5.1-26.5.5@sha256:0955d98c8a341898b7aa177477edf8a1e90569ae50bbe7598141c1270b773274` | 2026-05-22 릴리스. runtime `eclipse-temurin:21-jre`, user 65534 |
| PostgreSQL | `postgres:18.6-bookworm@sha256:1c59e2c3c818eaa0f0628f695b36e7c9e362d6b219b36a54a32df645cbd7e1af` | Keycloak 문서의 PostgreSQL 18.x 지원. 26.5.5 기동 로그에 경고 없음 확인 |
| 앱 base | `node:24.21.0-bookworm-slim@sha256:2fe369e969550cde8e867afc3fe370b260140cab4a23d467074295b42163d553` | LTS Node 24 |

## 이름·네트워크·주소

| 대상 | 고정값 | 노출 |
|---|---|---|
| Keycloak | `keycloak-lab-keycloak`, `172.30.0.20`, `keycloak.keycloak.test` | HTTPS `30080`을 `127.0.0.1:30080`에 publish |
| realm | `study`(우리), `partner-idp`(상대 대역), `master`(bootstrap admin `lab-admin`) | - |
| 공개 issuer | `https://keycloak.keycloak.test:30080/realms/study` | browser와 container가 같은 문자열 |
| 앱 A / B | `app-a.keycloak.test:30081`, `app-b.keycloak.test:30082`, callback `/callback` | loopback publish |
| API | `api:3000`, audience `lab-api` | bridge 내부만 |
| PostgreSQL | `postgres:5432` | bridge 내부만 |
| volume | `keycloak-lab-broker-db` | `down` 후에도 DB 보존 |

`.test`는 RFC 2606의 시험용 TLD다. Keycloak은 TLS를 직접 종료하고 `KC_HOSTNAME`·`KC_HTTPS_PORT`를 고정한다. reverse
proxy·`proxy-headers`·`hostname-strict=false`는 쓰지 않는다. Docker network alias로 container의
`keycloak.keycloak.test`는 Keycloak IP로, host의 같은 이름은 hosts 항목으로 loopback으로 해석된다.

## 실습 계정

| realm | 사용자 | 원본 | 권한 입력 |
|---|---|---|---|
| study | `local-user` | realm 파일 | `app-user` |
| partner-idp | `carol`, `dave` | partner realm, `partner-users`(둘), `partner-admins`(carol) | broker: 인증만, groups: group → role |

앱과 API는 `study` issuer 하나만 신뢰한다. 외부 issuer와 endpoint는 Keycloak의 identity provider 설정에 둔다.
`partner-idp` 인증 결과를 앱에 그대로 전달하지 않고 `study`가 자체 token을 발급한다.

비밀번호는 모두 `.state/secrets/`의 file secret이다. 문서·로그·명령줄에 쓰지 않는다.

## 상태 보존

web CA와 server private key, 비밀번호는 Git 제외 `.state/`에 만들고 필요한 service에만 read-only로 mount한다.
`up`은 기존 secret을 유지하며 `down`은 DB volume과 `.state`를 보존한다. `.state`만 삭제하면 DB에 저장된 비밀번호와
달라질 수 있으므로 초기화는 삭제 대상을 확인한 뒤 `reset --confirm DELETE-keycloak-lab`으로 한다.
기존 환경의 private state와 volume은 구성 개편 과정에서 자동 삭제하지 않는다. 이번 구조는 새 DB volume
`keycloak-lab-broker-db`를 쓴다. 이전 `keycloak-lab-keycloak-db`와 다른 보관 volume은 유지하고 `reset`도 제거하지 않는다.

기존 DB에서 identity provider를 삭제·재생성하면 외부 사용자 연결 확인이 필요할 수 있다. 신원 자동 연결을 켜서
우회하지 않으며 이전 구조의 in-place 변환은 기본 실습 경로가 아니다. `down` 후 `.state/stage`를 백업 이름으로
옮기고 `up`하여 새 DB에서 `base`부터 적용하되 `.state`의 기존 secret은 유지한다.

`--rewind`는 설정 객체를 이전 단계에 맞추는 기능이다. identity provider가 유지되는 단계 간 이동과 provider 자체를
삭제하는 `base --rewind`는 사용자 연결에 미치는 영향이 다르다. 후자의 재연결 확인을 일반 로그인 성공으로
간주하지 않으며 실제 검증 범위는 `verification.md`에 기록한다.
