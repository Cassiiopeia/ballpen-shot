# 현장 피드백 업로드 서버 (#184)

테스트 빌드 앱이 분석 진행 기록과 피드백 묶음(원본 영상, 디버그 데이터, 메모)을 NAS에 올리는 작은 서버.
정식 빌드는 이 서버를 부르지 않는다. 설계: `docs/superpowers/specs/2026-12-05-field-debug-feedback-design.md`

- 언어: Python 3.12, FastAPI + uvicorn + python-multipart (고정 버전 3개)
- 배포: 시놀로지 Container Manager 컨테이너 1개, 기존 Traefik(`traefik-network`, 엔트리포인트 `web`) 라벨 라우팅
- 외부 주소: DNS(DNS 전용) > DSM 역방향 프록시 443·80 > Traefik > 컨테이너. 주소는 레포에 적지 않는다 (NAS `.env`, 로컬 `~/.projectops/field_feedback_url`)

## API

| 요청 | 설명 | 응답 |
|---|---|---|
| `GET /v1/health` | 토큰 없이 상태 확인 | `{"status":"ok"}` |
| `POST /v1/sessions` | JSON `{device, app, video_meta, mode}` (64KB 이하, mode = quickest·fast·best) | 201 `{session_id, session_path}` |
| `POST /v1/sessions/{id}/events` | ndjson (1MB·1000줄 이하, 줄마다 JSON 객체) > `events.ndjson` 에 이어 씀 | `{accepted}` |
| `POST /v1/sessions/{id}/bundle` | multipart 파트 `video`(300MB 이하), `debug`(20MB), `note`(1MB). 다시 보내면 최신 판으로 바뀌고 이전 debug·note 는 `versions/` 에 보존 | `{issue_url, issue_status, session_path, bundle_version}` |

- 인증: `Authorization: Bearer <토큰>` (health 제외)
- 오류 형태: `{"error": 코드, "detail": 설명}`. 400 입력 오류, 401 토큰, 404 세션 없음, 413 크기 초과, 429 요청 과다(`Retry-After`), 507 디스크 부족
- `issue_status`: `created` 새 이슈, `exists` 이미 만든 이슈(다시 보내기), `disabled` 서버 이슈 생성 꺼짐, `failed` 생성 실패(묶음은 저장됨)
- `bundle_version`: 이 묶음의 판 번호 (첫 전송 1, 내용이 다른 재전송마다 +1, 바이트까지 같은 재전송은 그대로)
- 필드 이름 상세(권장 키): `app/issue_body.py` 가 읽는 키와 같다. camelCase·snake_case 모두 읽는다

## 저장 구조

```
{NAS 프로젝트 폴더}/field-feedback/YYYYMMDD/HHmmss_<기기>_<세션id>/
  session.json   세션 생성 정보 + bundleReceivedAt
  events.ndjson  진행 이벤트 (줄마다 receivedAt)
  video.mp4      원본 영상 (선 없는 원본)
  debug.json     전체 디버그 데이터
  note.json      메모·시점 목록
  issue.json     이슈 생성 표시 (서버·에이전트 도구 공통, 중복 생성 방지)
  versions/      같은 세션 재전송 시 이전 판 (재전송 전에는 없음)
    v1_20261206-022000/{debug.json, note.json}   v<판 번호>_<그 판을 받은 시각>
```

- 루트의 `debug.json`·`note.json` 은 항상 최신 판 (버전 보존 이전 폴더와 같은 구조). 영상은 세션당 1개라 최신만 남긴다 (300MB 중복 보관 안 함)
- 재전송이 오면 새 묶음 검증 통과 후, 루트에 있던 판을 `versions/v<번호>_<받은 시각>/` 로 복사하고 새 판으로 교체한다. 검증에 실패한 전송은 기존 판을 건드리지 않는다
- 이전 판 번호는 `versions/` 폴더 번호 기준이고 최신 번호 = 가장 큰 보존 번호 + 1. 버전 보존 이전에 받은 폴더는 첫 재전송 때 기존 파일이 v1 이 된다 (시각은 `session.json` 의 `bundleReceivedAt`)
- 저장 규칙의 원본: `contract/field_feedback_contract.json` 의 `uploadBundle.resend` (서버 시험과 앱 시험이 같은 값을 확인)
- 세션 id 는 서버가 발급한 16자 소문자 hex 만 받는다. 파일 이름은 고정이고 업로드 파일 이름은 무시한다
- 보관: 날짜 폴더 이름 기준 30일 지나면 자동 삭제 (시작 즉시 1회, 이후 6시간마다). 전체 삭제는 `field-feedback/` 폴더 하나만 지우면 끝

## 요청 수 제한 (기본값, `app/settings.py`)

| 대상 | 한도 |
|---|---|
| IP 당 | 60초 240회 |
| 토큰 당 | 60초 600회 |
| 토큰 실패 IP 당 | 60초 20회 (넘으면 429) |
| 묶음 업로드 | 토큰 당 1시간 30회 |

접속 IP 는 `X-Forwarded-For` 오른쪽부터 첫 공인 IP (DSM 이 붙인 실제 접속 IP, 앞쪽 위조값 무시).

## NAS 폴더와 비밀 파일

```
{NAS 프로젝트 폴더}/field-feedback-server/
  docker-compose.yml   src/docker-compose.yml 사본
  .env                 FIELD_FEEDBACK_HOST=<외부 호스트 이름>   (600)
  src/                 이 폴더 사본 (tests 제외)
  config/              (700, 컨테이너에 읽기 전용 마운트)
    app_tokens         앱 토큰. 한 줄에 하나, `sha256:<hex>` (평문도 허용). 파일만 바꾸면 재시작 없이 반영   (600)
    github.env         GITHUB_ISSUE_TOKEN=<전용 토큰>. 없거나 비면 서버 이슈 생성 꺼짐                  (600)
```

컨테이너는 NAS 계정 uid:gid(기본 1026:100)로 실행되어, 에이전트 ssh 계정이 세션 파일을 읽고 `issue.json` 을 쓸 수 있다.

## 배포

에이전트 도구가 저장 자격(`synology-chan4760`)으로 한 번에 처리한다.

```bash
python3 tools/field_feedback/field_feedback.py deploy-server   # 코드 업로드 > compose 빌드·기동 > 상태 출력
```

손으로 할 때: `src/` 교체 > `cd {서버 폴더} && sudo docker compose up -d --build`
(시놀로지 docker 경로: `/var/packages/ContainerManager/target/usr/bin/docker`).
컨테이너가 healthy 가 되어야 Traefik 이 라우팅한다 (첫 헬스 확인까지 약 30초).

## 앱 토큰 교체

```bash
python3 tools/field_feedback/field_feedback.py rotate-token                  # 새 토큰으로 바꿈 (이전 토큰 즉시 무효)
python3 tools/field_feedback/field_feedback.py rotate-token --keep-previous  # 이전 토큰도 유지 (교체 기간)
```

새 토큰 평문은 로컬 `~/.projectops/field_feedback_token`(600)에만 저장된다. 앱 빌드에 쓰려면 GitHub Secret `FIELD_FEEDBACK_TOKEN` 도 같은 값으로 바꾼다 (`/pro-github` secrets set, 값 출력 금지).

## 서버 이슈 자동 생성 켜기 (전용 토큰)

기본은 꺼짐. 켜려면 fine-grained PAT 를 **저장소 `Cassiiopeia/ballpen-shot` 하나, 권한 Issues read/write 만, 만료 90일**로 발급해 NAS 에만 둔다.
projectops 설정의 넓은 권한 PAT 는 NAS 에 두지 않는다.

1. NAS 에서 `{서버 폴더}/config/github.env` 작성: `GITHUB_ISSUE_TOKEN=<전용 토큰>` 한 줄
2. 권한: `chmod 600 {서버 폴더}/config/github.env`
3. 재시작 불필요 (묶음마다 파일을 다시 읽음). 시작 로그에 켜짐 여부를 남기고 싶으면 `sudo docker restart ballpen-field-feedback` > 로그 `issue creation enabled`
4. 끄기: 파일 삭제 또는 값 비우기

꺼져 있는 동안은 에이전트 도구가 대체 경로로 이슈를 만든다: `field_feedback.py create-issues --apply` (에이전트 PAT, `issue.json` 표시로 중복 방지).

## 시험

```bash
cd server/field_feedback
python3 -m venv .venv && .venv/bin/pip install -r requirements-test.txt
.venv/bin/python -m pytest -q
```

## 로그

메서드·경로·상태·시간만 남긴다. 헤더, 토큰, 본문, 영상 내용은 기록하지 않는다. 컨테이너 로그는 10MB × 3개로 순환.
