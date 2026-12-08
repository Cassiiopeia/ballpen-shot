# third_party

## pro_video_editor 2.2.4 (BSD-3, `pro_video_editor/LICENSE`)

pub 배포판의 `lib`, `android`, `darwin`, `linux`, `windows`, `pubspec.yaml`, `LICENSE` 사본 (example·test·assets 제외).
고친 곳에는 `ballpen-shot (#372)` 주석이 있다. 버전을 올릴 때 아래를 다시 적용한다.

- Android `ApplyImageLayer.kt`, `TimedStillImageOverlay.kt`: 정지 겹침 층을 효과 1개로 묶고 보이는 층만 디코드
- Darwin `VideoCompositor.swift`: 정지 겹침 층은 원본 데이터만 보관하고 합성하는 프레임에서 디코드

규칙 테스트: `docs/architecture/rules/no-eager-overlay-decode.rule`, `no-hosted-video-editor.rule`
