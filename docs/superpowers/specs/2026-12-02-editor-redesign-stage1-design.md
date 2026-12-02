# 볼펜샷 1단계 설계: 전체 화면 궤적 편집기와 새 디자인

이슈: https://github.com/Cassiiopeia/ballpen-shot/issues/2

## 의도

스윙 영상에 공 궤적을 얹어 보기 좋은 결과물을 만드는 앱. 사용자가 본 레퍼런스(골프 샷 궤적 앱)보다 다양하고, 예쁘고, 부드럽고, 쓰기 쉬워야 한다.
레퍼런스의 이름, 화면, 프리셋 이름을 베끼지 않는다. 볼펜샷의 고유 컨셉은 "펜"이다.

## 접근 (사용자가 2번 선택)

1. 한 번에 전부: 중간에 쓸 수 있는 상태가 없어 제외
2. **단계별**: 1단계 편집기와 디자인 > 2단계 보관함과 저장 > 3단계 영상 내보내기 > 4단계 수치, 녹화, 자동 추적
3. 꾸미기만 추가: 보관함과 내보내기가 빠져 제외

## 목표

- 영상이 화면을 채우는 편집기, 옵션을 바꾸면 궤적이 같은 화면에서 바로 바뀜
- 몇 점만 찍어도 매끈한 곡선, 점 이동과 삭제
- 프리셋 8종, 색, 선, 효과
- 재생 중 궤적이 끊기지 않고 부드럽게 그려짐 (60fps 목표)
- 단일 원본 디자인 토큰과 공통 컴포넌트

## 하지 않는 것 (이번 단계)

보관함, 저장, 기본값 지정, 내보내기, 수치 표시, 녹화, 자동 추적, 라이트 테마.
아직 동작하지 않는 기능의 버튼은 화면에 두지 않는다.

## 실패로 보는 것

- 도구를 고르려고 스크롤해야 함
- 재생 중 궤적이 뚝뚝 끊김
- 설명 문단, 추천 딱지 같은 군더더기 문구

## 내가 정한 것

- 상태 관리: `flutter_riverpod` 3 (`Notifier`), 코드 생성 없음
- 플랫폼: iOS, Android 우선. 웹은 동작 유지 (`PointerInterceptor` 유지)
- 다크 테마 고정
- 프레임 이동 단위: 1/60초
- 디자인 컴포넌트 접두사: `Bs`

## 폴더 구조

```
lib/
  main.dart                                  ProviderScope > BallpenShotApp
  app/ballpen_shot_app.dart
  presentation/design/
    tokens/   bs_colors.dart bs_spacing.dart bs_radius.dart bs_motion.dart bs_typography.dart
    theme/    bs_theme.dart
    components/ bs_glass_panel.dart bs_tool_button.dart bs_option_tile.dart
                bs_pill_button.dart bs_icon_button.dart bs_color_swatch.dart bs_scrubber.dart
  features/trajectory/
    domain/   trajectory_point.dart trajectory_style.dart trajectory_preset.dart trajectory_curve.dart
    presentation/ trajectory_painter.dart trajectory_preset_thumbnail.dart
  features/editor/
    application/ editor_state.dart editor_notifier.dart playback_clock.dart
    presentation/pages/editor_page.dart
    presentation/widgets/ ...
  features/home/presentation/pages/home_page.dart
test/
```

의존 방향: `features/*/presentation` > `application` > `domain`. `domain`은 `dart:ui`와 `flutter/foundation`만 쓴다. `presentation/design`은 `features`를 모른다.

## 계약 A: 디자인 시스템 (`lib/presentation/design`)

토큰 (모두 `abstract final class`, static const)

- `BsColors`: `background`(거의 검정 녹색 계열), `surface`, `surfaceRaised`, `glassFill`(반투명), `glassBorder`, `textPrimary`, `textSecondary`, `textDisabled`, `accent`(라임), `onAccent`, `danger`, `scrim`, `selectedFill`(밝은 흰색 계열), `onSelected`(어두운 색), `trajectoryPalette`(`List<Color>` 10색), `trajectoryPaletteNames`(`List<String>` 10개, 한국어)
- `BsSpacing`: `xxs 2, xs 4, sm 8, md 12, lg 16, xl 24, xxl 32`, `screenEdge 16`
- `BsRadius`: `sm 8, md 14, lg 20, xl 28, pill 999`
- `BsMotion`: `fast 150ms, normal 240ms, slow 400ms`, `curve`(easeOutCubic), `spring`(`Curves.easeOutBack` 계열, 과하지 않게)
- `BsTypography`: `title, headline, body, label, caption` (`TextStyle`, 색은 `BsColors.textPrimary`)
- `BsSizes`(bs_spacing.dart에 함께): `toolButton 60, optionTileHeight 76, iconButton 44, swatch 36, optionBandHeight 108, handleRadius 11, touchTarget 44`

테마: `ThemeData buildBsTheme()` (다크, `BsColors` 기반, Material 3)

컴포넌트 (모두 `StatelessWidget` 또는 필요 시 `StatefulWidget`, 눌림 시 살짝 축소되는 애니메이션, `Semantics` 라벨)

```dart
BsGlassPanel({required Widget child, EdgeInsetsGeometry? padding, double radius = BsRadius.xl})
    // BackdropFilter 블러 + glassFill + glassBorder
BsToolButton({required IconData icon, required String label, required bool isSelected, required VoidCallback onPressed})
    // 60x60, 아이콘 위 라벨 아래. 선택 시 selectedFill 배경 + onSelected 글자, AnimatedContainer
BsOptionTile({required String label, String? valueLabel, IconData? icon, Widget? preview,
    required bool isSelected, required VoidCallback onPressed})
    // 옵션 띠 안 타일. preview가 있으면 아이콘 대신 그림
BsPillButton({required String label, IconData? icon, required VoidCallback? onPressed, bool isPrimary = false})
BsIconButton({required IconData icon, required String semanticLabel, required VoidCallback? onPressed, bool hasGlassBackground = true})
BsColorSwatch({required Color color, required String semanticLabel, required bool isSelected, required VoidCallback onPressed})
    // 원형, 선택 시 흰 테두리 링 애니메이션
BsScrubber({required double value /*0..1*/, required ValueChanged<double> onChanged,
    ValueChanged<double>? onChangeStart, ValueChanged<double>? onChangeEnd, List<double> markers = const []})
    // 얇은 트랙, 드래그 시 굵어짐. markers는 찍은 점 위치 눈금
```

## 계약 B: 궤적 (`lib/features/trajectory`)

```dart
@immutable class TrajectoryPoint { final Duration time; final Offset position; /* 0..1 정규화, 영상 기준 */ }

enum TrajectoryTexture { solid, highlighter, chalk }     // 볼펜, 형광펜, 분필
enum TrajectoryTail { full, long, short }                // 전체 유지, 긴 꼬리, 짧은 꼬리
enum TrajectoryLineEnd { round, tapered }                // 둥글게, 뾰족하게(꼬리 쪽으로 가늘어짐)
enum TrajectoryEffectLevel { off, soft, strong }

@immutable class TrajectoryStyle {
  final Color color;
  final Color? gradientEndColor;        // null이면 단색, 있으면 시작>끝 그라데이션
  final double thickness;               // 기준 폭 390에서의 논리 픽셀, 2..14
  final TrajectoryTexture texture;
  final TrajectoryTail tail;
  final TrajectoryLineEnd lineEnd;
  final TrajectoryEffectLevel glowLevel;
  final TrajectoryEffectLevel shadowLevel;
  final bool isFadeOutEnabled;          // 마지막 점 이후 0.8초에 걸쳐 사라짐
  final bool hasBallMarker;             // 궤적 머리에 공 표식
  static const TrajectoryStyle fallback;
  copyWith(...), ==, hashCode           // gradientEndColor를 null로 되돌릴 수 있어야 함
}

class TrajectoryPreset { final String id; final String name; final TrajectoryStyle style; }
const List<TrajectoryPreset> trajectoryPresets;   // 8종: 볼펜, 형광펜, 네온, 분필, 혜성, 중계, 노을, 얇은 선

class TrajectoryCurve {
  factory TrajectoryCurve.fromPoints(List<TrajectoryPoint> points);   // 시간순 정렬 가정, 0개/1개 허용
  static const TrajectoryCurve empty;
  bool get isEmpty;
  Duration get startTime; Duration get endTime;
  List<Offset> get samples;                 // 정규화 좌표, centripetal Catmull-Rom, 구간당 24개
  double progressAt(Duration time);         // 0..1, 시작 전 0, 끝 이후 1. 점 사이 시간은 선형 보간
  Offset? positionAt(Duration time);        // 머리 위치
  List<Offset> samplesBetween(double startProgress, double endProgress);  // 양 끝은 보간된 정확한 위치 포함
}

class TrajectoryPainter extends CustomPainter {
  TrajectoryPainter({required this.curve, required this.style, required this.readPosition,
      required this.isFullPathVisible, required Listenable repaint}) : super(repaint: repaint);
  final Duration Function() readPosition;   // 매 프레임 현재 영상 시각
}
// 정적 미리보기용: TrajectoryPainter.preview({required TrajectoryStyle style}) > 고정 포물선을 끝까지 그림

class TrajectoryPresetThumbnail extends StatelessWidget { const ({required TrajectoryStyle style}); }
```

그리기 규칙

- 두께는 `thickness * size.width / 390`
- 꼬리: `full`은 0부터 현재 진행까지, `long`은 진행에서 뒤로 0.45, `short`는 0.18 길이만
- `tapered`: 꼬리 쪽 굵기 0.15배 > 머리 쪽 1배 (구간별 굵기 변화)
- `highlighter`: 불투명도 0.55, 굵기 1.8배, `StrokeCap.square`
- `chalk`: 약간 거친 가장자리 (고정 시드 난수로 굵기와 불투명도 미세 변동, 프레임마다 떨리지 않게)
- 글로우: 같은 경로를 블러로 한 번 더 (soft sigma = 굵기*0.8, strong = 굵기*1.8) + strong일 때 밝은 심지
- 그림자: 검정 0.35/0.6 불투명도, 아래로 굵기*0.5 이동, 블러
- 페이드 아웃: `endTime` 이후 800ms 동안 전체 불투명도 1 > 0
- `isFullPathVisible`이면 시각과 무관하게 전체 경로
- `shouldRepaint`는 curve, style, isFullPathVisible 동일성 비교만. 시각 변화는 `repaint`로 처리
- 프레임마다 `Path`와 `Paint`를 불필요하게 새로 만들지 않도록 캐시 (curve와 size가 같으면 화면 좌표 표본 재사용)

단위 테스트: 보간이 찍은 점을 지나는지, `progressAt` 경계, `samplesBetween` 끝점, 점 0/1/2개, `copyWith`.

## 계약 C: 편집기 (`lib/features/editor`, `features/home`, `app`)

```dart
enum EditorTool { preset, color, line, effect, video }

@immutable class EditorState {
  final List<TrajectoryPoint> points;       // 시간순
  final TrajectoryStyle style;
  final String? selectedPresetId;           // 스타일을 손으로 바꾸면 null
  final EditorTool? selectedTool;           // null이면 옵션 띠 닫힘
  final int? selectedPointIndex;
  final bool isMirrored;
  final bool isFullPathVisible;
  final double playbackSpeed;               // 0.25, 0.5, 1.0
  final bool canUndo; final bool canRedo;
  TrajectoryCurve get curve;                // points가 바뀔 때만 새로 계산
}

class EditorNotifier extends Notifier<EditorState> {
  addOrReplacePoint(Duration time, Offset normalizedPosition)   // 같은 시각(±8ms)이면 교체
  movePoint(int index, Offset normalizedPosition)               // 드래그 중: 되돌리기 기록은 드래그 시작 시 1회
  beginPointDrag(int index) / endPointDrag()
  removePoint(int index)
  selectPoint(int? index)
  applyPreset(TrajectoryPreset preset)
  updateStyle(TrajectoryStyle Function(TrajectoryStyle) change)
  selectTool(EditorTool tool)                                   // 같은 도구 다시 누르면 닫힘
  toggleMirror() / toggleFullPath() / setPlaybackSpeed(double)
  undo() / redo()                                               // 점과 스타일 변경 대상, 최대 50단계
  reset()
}
final editorProvider = NotifierProvider.autoDispose<EditorNotifier, EditorState>(EditorNotifier.new);
```

`PlaybackClock` (`ChangeNotifier`, `ValueListenable<Duration>`)
- video_player는 위치를 드문드문 알려 주므로, 재생 중에는 `Ticker`로 마지막 보고 위치 + 경과 시간 * 속도를 계산해 매 프레임 값 제공
- 정지, 탐색 시 컨트롤러 값으로 즉시 맞춤. 영상 길이로 clamp. 보고 위치와 120ms 이상 어긋나면 보정

화면 흐름

- `HomePage`: 앱 이름, 한 줄 소개, 궤적이 그려지는 애니메이션 그림(`TrajectoryPainter` 재사용, 반복 재생), 주 버튼 "영상 고르기". 영상 선택 실패 시 한 줄 오류
  - 그림·이름·소개 묶음은 버튼 위 영역 가운데, 주 버튼은 하단 안전 영역 위 `BsSpacing.screenEdge` 여백으로 고정
- 영상 선택(`file_picker`) > `VideoPlayerController` 초기화 > `EditorPage`로 이동 (페이드 + 살짝 확대 전환)
- `EditorPage` (검정 배경 `Stack`)
  - 영상: 화면 안에 비율 유지로 최대 크기. 좌우 반전은 영상과 궤적 둘 다 `Transform`
  - 영상 확대·이동: 두 손가락으로 1배~5배 확대와 이동, 확대 상태에서는 빈 곳 한 손가락 끌기로도 이동. 영상·안내선·궤적·손잡이 층이 함께 변환 (바깥 확대·이동 > 안쪽 좌우 반전). 확대하면 가장자리를 뷰포트 절반까지 안쪽으로 끌어올 수 있어 도구 줄에 가린 부분도 조작 가능. 재생 중에도 확대 유지
  - 확대 상태 `CanvasZoom`(배율, 이동)은 화면 표시용이라 `EditorState` 밖 (`EditorScreenLayout`이 `ValueNotifier`로 소유)
  - 터치는 변환 밖 맨 위 `EditorCanvasGestureLayer`가 뷰포트 좌표로 받고, 좌표 변환·손잡이 판정·끌기 동작 결정은 `application/`의 `CanvasZoom`, `CanvasViewTransform`, `CanvasGestureMode`
  - 위 왼쪽 닫기, 위 오른쪽 되돌리기와 다시 실행. 확대 상태에서만 되돌리기 왼쪽에 "원래 크기" 버튼 (누르면 애니메이션으로 1배). 두 번 탭 복귀는 없음 (한 번 탭 점 추가 지연 방지)
  - 오른쪽 세로 도구 줄 (`BsToolButton` 5개: 프리셋, 색상, 선, 효과, 비디오), 유리 패널 없이 각 버튼이 유리
  - 아래: 재생 줄 (재생/정지, `BsScrubber` + 점 눈금, 이전/다음 프레임) + 옵션 띠 (`BsGlassPanel`, 도구 전환 시 `AnimatedSwitcher` 페이드+슬라이드, 닫힐 때 `AnimatedSize`)
  - 점이 0개이고 정지 상태면 영상 가운데 "공 위치를 찍어 주세요" 한 줄
- 옵션 띠 내용
  - 프리셋: 가로 스크롤 `BsOptionTile` + `TrajectoryPresetThumbnail`
  - 색상: `BsColorSwatch` 10개 가로 스크롤 + 그라데이션 켜기/끄기
  - 선: 두께(가늘게 3 / 보통 5 / 굵게 9), 꼬리(전체/길게/짧게), 선 끝(둥글게/뾰족하게). 타일을 누르면 다음 값으로 순환, `valueLabel`에 현재 값
  - 효과: 글로우(끔/약하게/강하게), 그림자(끔/약하게/강하게), 페이드 아웃(끔/켬), 공 표식(끔/켬)
  - 비디오: 속도(0.25x/0.5x/1x), 좌우 반전, 전체 궤적
- 점 조작 (정지 상태에서만)
  - 빈 곳 탭: 현재 시각에 점 추가
  - 점 손잡이 탭: 그 시각으로 이동 + 선택
  - 손잡이 드래그: 이동 (손가락에 가려지지 않게 드래그 중 확대 링)
  - 손잡이 길게 누르기: 삭제 (햅틱)
  - 손잡이는 별도 `CustomPaint` 층, 재생 중 숨김
  - 손잡이 모양: 공이 보이도록 속이 빈 고리(밝은 테두리 + 얇은 어두운 외곽선)와 작은 가운데 점, 선택 점은 `BsColors.accent` 고리
  - 안내선: 정지 상태에서 곡선 전체(`TrajectoryCurve.samples`)를 얇은 반투명 선으로 스타일 궤적 아래에 표시, 재생 중 숨김. 곡선·크기가 같으면 `Path` 재사용. 스타일 궤적은 그대로 현재 시각 기준
  - 손잡이·안내선 크기와 손잡이 판정 반경은 확대해도 화면 기준 일정 (배율로 나눠 그림)
  - 끌기 규칙: 두 손가락 = 확대·이동 / 손잡이 위 한 손가락 = 점 이동 (확대 상태에서도 영상 이동보다 우선) / 빈 곳 한 손가락 = 확대 상태에서만 영상 이동, 1배에서는 아무 일 없음
- 성능: 재생 시각으로 다시 그리는 것은 궤적 `CustomPaint`(`RepaintBoundary`)와 스크러버뿐. 도구 줄과 옵션 띠는 `editorProvider`의 `select`로 필요한 값만 구독
- 문구: 버튼은 하는 일 그대로. 설명 문단 없음

테스트: `EditorNotifier` (추가/교체/이동/삭제/되돌리기/프리셋), 규칙 테스트(`lib/features` 안에서 `Color(0x`, `Colors.`, `EdgeInsets.` 숫자 직접 사용, `showModalBottomSheet(` 금지. 예외: `trajectory_preset.dart`의 프리셋 색 정의, `trajectory_painter.dart`의 그림자 검정).

## 코딩 규칙

- 한국어 주석, 한 줄 요약과 블록 머리글만. 문장체("~합니다") 금지
- boolean은 `is/has/can/should`, 약어 금지, 파일당 300줄 이하 목표
- 화면 코드에 색, 숫자 간격, 글자 크기 직접 사용 금지 (토큰 사용)

## 검증

`flutter analyze` 무경고, `flutter test` 통과, iOS 시뮬레이터와 Android 에뮬레이터, 웹에서 실제 영상으로 동작 확인과 캡처.
