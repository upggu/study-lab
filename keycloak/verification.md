# Keycloak 실습 검증 기록

최신 확인일: **2026-11-17**. 실행한 결과만 기록하며 비밀번호·개인키·token과 원본 로그는 싣지 않는다.
이전 구성의 실행 기록은 Git 이력에 있다.

## 환경과 시작 상태

macOS 27.0.1 arm64, Colima 0.10.3 (4 CPU / 8 GiB), Docker Engine 29.5.2,
Compose 5.5.1, Node 24.21.0, Keycloak 26.5.5, keycloak-config-cli 6.5.1-26.5.5, PostgreSQL 18.6.
Docker가 정지한 상태에서 Colima를 시작했다. 기존 `.state`의 web CA·secret을 재사용하고 새
`keycloak-lab-broker-db` 볼륨에서 `up`과 여섯 단계 전체를 실행했다. 이전 DB와 디렉터리 볼륨은 삭제하지 않았다.
외부 신원 대역은 같은 Keycloak의 `partner-idp` realm 하나다.

## 단계별 적용과 검사

각 행은 `./lab.sh apply <단계>` 뒤 `./lab.sh verify <검사>`를 실행했다. `app-b`의 검사 이름은 `sso`다.
모든 apply는 realm export YAML을 keycloak-config-cli로 적용했고 exit 0이었다.

| 단계 / 검사 | 관찰 결과 |
|---|---|
| `up` | postgres·keycloak healthy, stage none |
| `base` | study realm 생성, discovery issuer `https://keycloak.keycloak.test:30080/realms/study` |
| `app-a` | local-user Code + PKCE S256 로그인, 틀린 비밀번호 거부 |
| `app-b` / `sso` | 앱 A에서 한 번 인증한 cookie로 앱 B 로그인, 추가 비밀번호 없음 |
| `api` | 무토큰 401, local-user user 200/admin 403, audience lab-api와 app-user role |
| `broker` | carol·dave가 partner-idp에서 인증, study token으로 API 403/403, 외부 비밀번호 오답 거부 |
| `groups` | carol groups `/api-admins,/app-users`, role app-user·api-admin, API 200/200 |
| `groups` | dave groups `/app-users`, role app-user만, API 200/403 |

broker/groups 모두 새로운 cookie jar로 실제 Authorization Code redirect와 로그인 form을 거친다.
API 결과 검사는 매번 study issuer와 lab-api audience도 확인한다. 비밀번호 grant로 앱 로그인을 대체하지 않았다.

## 깨뜨리기와 복구

누적 단계 계약에 따라 아래 장애는 현재 `realm/study/groups.yaml`에서 해당 필드만 변경하고
`apply groups`로 적용했다. 매 항목 뒤 원본 파일을 복원하고 재적용한 뒤 정상 검사를 통과했다.

| 변경 | 장애 관찰 | 복구 결과 |
|---|---|---|
| local-user `enabled: false` | `verify app-a`에서 사용자 인증 거부 | true 복원 후 verify app-a 정상 |
| 앱 B redirect URI를 `/wrong-callback`으로 변경 | `verify sso`에서 HTTP 400 | callback 복원 후 verify sso 정상 |
| 앱 A redirect URI를 `/wrong-callback`으로 변경 | `verify app-a` 실패: Keycloak HTTP 400 | 원래 callback 복원 후 groups 정상 |
| local-user의 직접 app-user role 제거 | `verify api` 실패: user/admin 403/403 | role 복원 후 groups 정상, 재시작 후 verify api 정상 |
| partner-idp `enabled: false` | `verify groups`에서 외부 로그인 실패 | true 복원 후 두 사용자 groups 정상 |
| admin group mapper 조건을 `/missing-admins`로 변경 | 이미 로그인했던 carol도 새 외부 로그인 후 `/app-users`만, admin role 없음, API 200/403 | 조건 복원 후 carol 200/200 |
| `/api-admins`의 `realmRoles: []` | carol의 두 group은 유지, api-admin role만 없어져 API 200/403 | role 상속 복원 후 200/200 |
| `study-groups`의 `access.token.claim: false` | groups claim 빈 배열, carol 200/200·dave 200/403과 role은 유지 | true 복원 후 groups claim 정상 |

권한 연결을 끊는 검사는 `verify groups-no-admin`, `verify groups-no-role`, `verify groups-no-claim`으로
각 장애 상태를 명시적으로 검사했다. 단순히 정상 검사가 실패한 것만으로 장애 원인을 판정하지 않았다.
FORCE의 회수와 재부여는 같은 기존 사용자에 대해 새 외부 로그인으로 확인했다. 기존 token의 즉시 무효화는 검증하지 않는다.

## 되감기와 보존

| 명령 | 결과 |
|---|---|
| groups에서 `apply broker` | exit 1, `--rewind` 요구 |
| `apply broker --rewind` → `verify broker` | group과 mapper 제거, 기존 외부 사용자 API 403/403, IdP 유지 |
| `apply groups` → `verify groups` | 그룹·역할·claim 복구, carol 200/200·dave 200/403 |
| `down` → `up` | stage groups, 5개 service healthy, 재적용 없이 DB 보존 |
| 재시작 후 `verify base/app-a/sso/api/groups` | 모두 통과 |
| 재시작 전후 `.state/secrets/*`, `web-ca/*`, `stage` 해시 비교 | 모두 동일, 값과 해시는 문서에 공개하지 않음 |
| `reset` | dry run만 실행, 삭제 대상 출력 |

초기 client의 `protocolMappers: []`도 별도 임시 realm에서 검증했다. API 단계 설정을 적용한 뒤
app-b 단계 설정으로 되돌리고 Admin REST로 두 앱의 mapper 목록이 빈 배열임을 확인했다.
임시 realm과 검사용 파일은 제거했다. 실제 study realm의 권한 되감기는 위 broker 단계로 검사했다.

## 실행 중 발견하고 고친 점

- 기존 SSO 검사에서 앱 callback으로 향하는 정상 redirect까지 로그인 form 탐색기가 따라가려 했다.
  해당 앱의 정확한 callback이면 응답을 반환하고 기존 finishLogin이 처리하도록 고친 뒤 sso가 통과했다.
- config-cli에서 컬렉션 필드를 생략하면 기존 객체가 남는다. 모든 단계에 사용하지 않는 컬렉션도 빈 목록/객체로
  명시했다. 이전 DB에서 `base --rewind` 실행 시 client·role·group·기존 디렉터리 component·IdP 삭제 로그를 확인했다.
- IdP를 삭제해도 기존 외부 사용자 자체는 남을 수 있다. 이전 DB에서 base로 되감고 broker를 다시 적용하자
  첫 로그인 계정 연결 확인 화면에서 검사가 멈췄다. 자동 계정 연결로 우회하지 않고 새 DB에서 전체 실습을 검증했다.
  이전 환경 전환 절차와 보존 범위는 README에 있다.
- broker 단계에서는 권한을 직접 부여하지 않는다. 직접 role이 남아 group 권한 회수를 가리는 일을 피하고,
  groups 단계에서 처음으로 claim→group→role→claim을 만든다.

## 사이트와 미검증 범위

사이트 `npm run check`(콘텐츠 검사·빌드·렌더된 링크 검사)가 통과했다. 컨테이너 실습 결과와 별개의 증거다.
네이티브 Ubuntu + Docker Engine, TLS 재서명 프록시, 사람의 브라우저 UI, 실제 외부 IdP·AD FS,
SAML·운영 HA는 이번 변경에서 재실행하지 않았다. 이 기록은 macOS Compose와 스크립트 로그인 결과다.
