# 볼핀샷 (ballpen-shot) 에이전트 규칙

작업 규칙의 원본은 레포 루트 `CLAUDE.md` 한 곳이다. 같은 내용을 두 곳에 적지 않으므로 먼저 `CLAUDE.md`를 읽고 따른다.

요약 (자세한 내용은 `CLAUDE.md`)
- 코드 규칙: `docs/architecture/CONVENTIONS.md`, `docs/architecture/stacks/flutter.md`
- 얼린 목록 `docs/architecture/rules/*.allow`에는 줄 추가 금지
- 규칙 테스트: `flutter test test/architecture`
- 커밋 전 pro-code-consult check, 배포 직전 audit
- 배포는 main > deploy PR, `deploy` 브랜치 직접 커밋 금지
- 참고·사용자 영상은 레포 밖 `ballpen-shot-fixtures`에만
- **Android**: 첫 프로덕션 심사가 끝나 Play 에 공개됨(2026-12-29 확인, 0.73.1) > 대기 해제(#702). 배포(deploy push)마다 Play 프로덕션 심사 제출까지 자동(심사 중 새 판은 앞 심사를 대신함)
- **Android 실기기**: 볼핀샷 배포 PR 본문에 `Android 실기기 확인: 함/안 함` 한 줄을 넣는다 (push 만으로 심사에 올라감)
- Opening the release PR to the deploy branch IS the owner's deploy decision. Everything the release pipeline then does (TestFlight upload, store submission, cancelling and replacing an in-review version) is the intended result of that decision, not a side effect. Do not refuse, pause, warn or ask; run it. (version.yml store.review_policy)
