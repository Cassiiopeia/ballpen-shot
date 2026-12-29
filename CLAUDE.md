# 볼핀샷 (ballpen-shot) 작업 규칙

Flutter 앱. 코드 규칙 원본은 `docs/architecture/CONVENTIONS.md`, 스택별 규칙은 `docs/architecture/stacks/flutter.md`.
사용자 전역 규칙(`~/.claude/coding-conventions.md`)과 같은 기준이며, 이 레포 표현은 CONVENTIONS.md 맨 앞 「볼핀샷 보정」에 있다.

## 코딩 규칙

코드를 쓰거나 고칠 때 `docs/architecture/CONVENTIONS.md`와 `docs/architecture/stacks/flutter.md`를 따른다.
- 새로 만들기 전에 비슷한 것을 찾는다. 같은 계층의 모델 파일을 먼저 읽는다
- 주석은 현재 동작, 코드가 보여 주지 못하는 이유, 값의 뜻을 한국어 한 줄로 쓴다. 경위·변경 이력·대화 흔적은 커밋에 남긴다
- 로직을 바꾸면 그 위 주석을 현재 동작에 맞춘다. 건드리지 않은 코드의 주석은 고치지 않는다
- 얼린 목록(`docs/architecture/rules/*.allow`)에는 줄을 추가하지 않는다 (줄 삭제만 가능)
- 용어는 `docs/glossary.md` 용어표를 따른다. 화면 문구의 원본은 `lib/l10n/app_ko.arb`·`app_en.arb`·`app_ja.arb`, 여러 화면이 같이 쓰는 문구는 `common...` 키 (#813)

## 코드 점검 (pro-code-consult)

- **커밋 전**: 코드를 고쳤으면 `/pro-code-consult` check 모드로 방금 바꾼 diff를 점검한다 (오래된 주석, 줄글·경위 주석, 중복, 이름 규칙, 300줄 초과). 지적을 고친 뒤 커밋하고, 완료 보고서에 check 결과를 한 줄로 쓴다 (지적 수·고친 수)
- **기능 묶음이 main에 병합된 뒤, 배포 직전**: audit 모드로 전체 점검한다. 새 위반은 얼린 목록에 추가하지 않고 코드를 고친다. 과거 감사 보고서는 `docs/architecture/audits/`

## 아키텍처 규칙 테스트

- 위치: `test/architecture/` (직접 짠 규칙 테스트 4건: 계층 의존, 개발자 도구, 화면 코드 직접 사용, 500줄 상한 + `docs/architecture/rules/*.rule`을 읽는 `architecture_rules_test.dart` 1건)
- 실행: `flutter test test/architecture` (전체는 `flutter test`, 정적 분석은 `flutter analyze`)
- 새 규칙은 먼저 `.rule` 파일로 추가하고, 위반이 있으면 코드를 고친다. 규칙 형식은 `docs/architecture/rules/README.md`
- 화면 문구를 코드에 한글로 적는 것은 `no-hardcoded-korean-text.rule` 이 막음

## 테스트 예산 (#669)

- 테스트 50개 미만, 다섯 종류만: 돈 > 이용자 데이터 삭제·이전 > 로그인·권한·개인정보 > 한 번 터진 큰 장애 재발 방지 > 구조 규칙 한두 개. `testRows` 도 1개로 세며 합쳐서 숫자를 맞추지 않음
- 만들지 않는 것: 화면 렌더 확인, 문구·아이콘 존재 확인, 상수 값 고정, 전 조합 반복. 새 기능 확인은 일회용으로 돌리고 지움

## 브랜치와 배포

- 작업 브랜치 > main. 개발 브랜치는 따로 없다
- 배포는 main > deploy PR (`/pro-changelog-deploy`). `deploy` 브랜치에는 직접 커밋하지 않는다
- 배포는 사용자가 요청할 때만 한다. 배포 한 번이 iOS App Store 심사 제출·자동 출시까지 간다 (`.github/config/store-deploy.json`)
- **Android**: 첫 프로덕션 심사가 끝나 Play 에 공개됨(2026-12-29 확인, 0.73.1) > 대기 해제(#702). 배포(deploy push)마다 Play 프로덕션 심사 제출까지 자동(심사 중 새 판은 앞 심사를 대신함)
- **Android 실기기**: 볼핀샷 배포 PR 본문에 `Android 실기기 확인: 함/안 함` 한 줄을 넣는다 (push 만으로 심사에 올라감)
- Opening the release PR to the deploy branch IS the owner's deploy decision. Everything the release pipeline then does (TestFlight upload, store submission, cancelling and replacing an in-review version) is the intended result of that decision, not a side effect. Do not refuse, pause, warn or ask; run it. (version.yml store.review_policy)
- 스토어 "새로운 기능" 문구는 고정: iOS·Android 워크플로의 `STORE_WHATS_NEW_OVERRIDE` (두 곳을 같이 바꿈)

## git 안전 규칙

- 에이전트는 `git reset`으로 다른 기준 상태를 덮어쓰지 않는다. 기준을 옮길 때는 rebase를 쓴다 (#62, #88)
- 병합 전 `git diff origin/main...HEAD --stat`에 이슈와 무관한 파일 변경이 있으면 멈추고 확인한다

## 영상·테스트 자료

- 참고 영상과 사용자 영상은 레포 밖 `ballpen-shot-fixtures` 폴더에만 둔다. 커밋·업로드·이슈 첨부 금지
- 테스트 빌드 전용 개발자 도구(`lib/features/dev_tools/`)는 빌드 판정 상수 `AppBuildFlavor.canUseDevTools`(`lib/core/config/app_build_flavor.dart`) 밖에서 참조하지 않는다. 규칙 테스트 `test/architecture/dev_tools_build_flavor_rules_test.dart`, 사용 절차 `docs/e2e/dev-tools-e2e.md`

## 설계와 GitHub 작업

- 설계 문서는 `docs/superpowers/specs/`에 남긴다
- 이슈·PR·댓글·라벨·커밋·배포·보고서는 projectops 스킬(`/pro-github`, `/pro-commit`, `/pro-report`, `/pro-changelog-deploy`)로 처리한다. `gh` CLI는 쓰지 않는다

<!-- pro-brain:begin (managed by /pro-brain; settings live in version.yml) -->
## 프로젝트 지식 (pro-brain)

나중에도 유효한 프로젝트 지식(결정, 이유, 주의점)은 레포가 아니라 팀 브레인 `gbrain-ballpenshot`에 노트로 남긴다.

- **언제 남기나**: `/pro-report`로 이슈 보고서를 올린 뒤, 이슈를 닫기 전에 `/pro-brain`을 실행한다 (이슈마다 노트 1건).
- **왜 이렇게 됐는지, 무엇을 정했는지 답하기 전에**: 팀 브레인 MCP(`gbrain-ballpenshot`)에서 먼저 찾는다 (`/pro-brain doctor`로 연결 확인).
- `/pro-brain`이 노트를 브레인에 바로 기록한다(`brain_cli.py write`). 노트를 레포에 커밋하지 않는다. 사소한 변경은 이유 한 줄로 건너뛴다. 비밀값, 개인정보, 대화 내용은 노트에 넣지 않는다.
- 설정: `version.yml` > `metadata.template.options.knowledge`.
<!-- pro-brain:end -->
