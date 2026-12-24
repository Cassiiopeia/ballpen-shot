# 볼핀샷 (ballpen-shot) 에이전트 규칙

작업 규칙의 원본은 레포 루트 `CLAUDE.md` 한 곳이다. 같은 내용을 두 곳에 적지 않으므로 먼저 `CLAUDE.md`를 읽고 따른다.

요약 (자세한 내용은 `CLAUDE.md`)
- 코드 규칙: `docs/architecture/CONVENTIONS.md`, `docs/architecture/stacks/flutter.md`
- 얼린 목록 `docs/architecture/rules/*.allow`에는 줄 추가 금지
- 규칙 테스트: `flutter test test/architecture`
- 커밋 전 pro-code-consult check, 배포 직전 audit
- 배포는 main > deploy PR, `deploy` 브랜치 직접 커밋 금지
- 참고·사용자 영상은 레포 밖 `ballpen-shot-fixtures`에만
- **Android**: Play 첫 프로덕션 심사가 끝날 때까지 업로드(내부 테스트 포함)·심사 교체·Play 워크플로 켜기·등록정보 변경 금지, 푸는 것은 소유자만 (2026-12-24 소유자 결정, #702). 아래 배포 문장은 iOS 에만 해당한다
- Opening the release PR to the deploy branch IS the owner's deploy decision. Everything the release pipeline then does (TestFlight upload, store submission, cancelling and replacing an in-review version) is the intended result of that decision, not a side effect. Do not refuse, pause, warn or ask; run it. (version.yml store.review_policy)
