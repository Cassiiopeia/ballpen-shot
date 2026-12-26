# third_party

## pro_video_editor 2.2.4 (BSD-3, `pro_video_editor/LICENSE`)

pub 배포판의 `lib`, `android`, `darwin`, `linux`, `windows`, `pubspec.yaml`, `LICENSE` 사본 (example·test·assets 제외).
고친 곳에는 `ballpen-shot (#372)` 주석이 있다. 버전을 올릴 때 아래를 다시 적용한다.

- Android `ApplyImageLayer.kt`, `TimedStillImageOverlay.kt`: 정지 겹침 층을 효과 1개로 묶고 보이는 층만 디코드
- Android `RenderVideo.kt`, `ConfigurableInAppMp4Muxer.kt`: 진행률을 파일에 쓴 영상 시각으로 계산 (Media3 진행률은 인코딩이 남아도 100%, #674)
- Android `VideoSequenceBuilder.kt`, `HoldFirstFrameEffect.kt`: 멈춘 화면 구간이 영상 트랙 끝 뒤면 마지막 프레임까지 당김 (#781)
- Android `RenderConfig.kt`(`VideoClip.sourceDurationUs`), `VideoSequenceBuilder.kt`, `RenderVideo.kt`: 시작만 자른 구간 길이에서 시작을 뺌 (안 빼면 멈춘 화면이 잘라낸 시간만큼 길어짐, #956)
- iOS `VideoSequenceBuilder.swift`, `VideoClip.swift`, `RenderVideo.swift`: 멈춘 화면 구간이 영상 트랙 끝을 넘으면 넘은 만큼 당김 (#781)
- Darwin `VideoCompositor.swift`: 정지 겹침 층은 원본 데이터만 보관하고 합성하는 프레임에서 디코드

규칙 테스트: `docs/architecture/rules/no-eager-overlay-decode.rule`, `no-hosted-video-editor.rule`
