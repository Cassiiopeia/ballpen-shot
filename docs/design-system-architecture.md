# 아키텍처·디자인 시스템 (#42)

## 구조

```
lib/
  core/                 앱 공통 (features 모름)
  presentation/design/  디자인 시스템 (features 모름)
    tokens/             색 BsColors, 유리 판 BsGlass, 간격·크기 BsSpacing/BsSizes, 반경, 글자, 움직임
    components/         Bs* 컴포넌트 (BsSurface, BsGlassPanel, showBsBottomSheet, showBsConfirmDialog ...)
    theme/              buildBsTheme
  features/<기능>/      presentation > application > domain / data
```

기능 간 의존 방향: trajectory <- auto_track / library <- analysis_queue / editor <- home (순환 금지)

## 공용 디자인 시스템 (#336)

값과 화면 규칙의 원본은 `docs/superpowers/specs/2026-12-08-app-design-system-redesign-design.md`.

| 부품 | 하는 일 |
|---|---|
| `BsPressable` | 눌림 축소·튕김, 햅틱, 동작 줄이기, 읽기 도구. 모든 누름이 이것을 거침 |
| `BsPillButton` / `BsIconButton` / `BsFilterChip` | 주 56·줄 안 40 / 원형 44·48 / 칩 36 |
| `BsPanel` / `BsCardGroup` / `BsListRow` / `BsSectionLabel` | 판, 줄 묶음 판, 목록 줄, 판 밖 구역 이름 |
| `BsSheetTitle` / `BsHeadline` | 목록·옵션 시트 머리 줄, 결과·확인 시트의 가운데 큰 제목 |
| `BsIllustration` / `BsEmptyState` | 마스코트 그림(종류로 고름), 빈 상태 |
| `BsTopBar` | 원형 뒤로 + 가운데 제목 |
| `showBsBottomSheet` | 손잡이 시트, 튕기며 올라옴 |
| `BsSwitch` / `BsSegmentedControl` / `BsAnimatedSize` | 토글, 고르기 한 줄, 높이 변화 |

규칙 테스트 (`docs/architecture/rules/`): `no-material-control-in-features`, `no-raw-tap-handler-in-features`, `no-raw-divider-in-features`, `no-raw-animated-size`.

## 유리 디자인

- 면은 기본 단색, 테두리·그림자 없이 밝기 차로 구분 (`BsSurface`, #79·#336). 유리는 편집 화면 아래 판(타임라인, 옵션 시트, 탭 줄) 한 곳만 `BsGlassPanel` (#309).
- `BsGlassPanel`: 뒤 화면 흐림 > 채도 1.5배·밝기 0.135배 + 위 가장자리 1px 반사광. 값은 `BsGlass` 토큰. 고대비 설정, 메모리 낮은 기기(메모리 예산 등급 low)는 불투명 판.
- 뒤 흐림(BackdropFilter)은 `bs_glass_panel.dart` 밖에서 쓰지 않음 (규칙 `no-direct-backdrop-filter`). 화면에서 BoxShadow를 직접 쓰지 않음.
- 제목 위계: `headline`(시트·대화상자 큰 말) > `sectionTitle`(판 제목, 줄 이름) > `body`·`label`·`meta`·`caption`.
- 확인 대화상자: 취소와 확인 한 쌍, 강조는 하나만 (위험 동작은 확인이 경고색, 아니면 강조색).

## 무대 화면 기준 (#1049)

새 버전 안내(#1045)에서 뽑은 공통 기준. 첫 실행, 빈 홈, 분석 중, 저장 완료, PRO 가 씀. 편집·보관함은 영상이 주인공이라 쓰지 않음.

| 부품 | 하는 일 |
|---|---|
| `BsStageLayout` | 검정 무대 > 장면(남는 높이) > `stageTitle` 제목 > `stageBody` 설명 > 버튼. 차례로 올라옴, 큰 글자는 글·버튼 칸이 스크롤 |
| `BsLightSweep` | 그림 위를 지나가는 빛 한 줄기. 검은 바탕은 그대로, 동작 줄이기면 빛 없음 |

- 색은 무채색, 강조는 흰 주 버튼 하나 (`BsPillButton` isPrimary + isExpanded, 그 아래 isTextOnly)
- 화면마다 움직임 하나: 장면이 이미 움직이면(영상) `BsLightSweep` 을 겹치지 않음
- 값 원본: `renderStage`·`lightSweep`(색), `stageStep`·`lightSweepPeriod`(시간), `stageMinimumSceneHeight`(크기)
- 화면 전환은 `BsFadeScaleRoute`
- 안 씀: 카드 + 아이콘 + 설명 나열, 마스코트, 만화풍 배경, 영상 위 글 상자

## 규칙 테스트 (`test/architecture`)

| 테스트 | 막는 것 |
|---|---|
| screen_code_rules | features의 `Color(0x`, `Colors.`, 숫자 간격·크기·모서리, `fontSize`, `Image.asset`·`AssetImage`, `ListTile`, `BackdropFilter`, `BoxShadow`, 직접 만든 진행 원 |
| file_length_rules | `lib/` 의 500줄 넘는 파일 |
| layer_dependency_rules | 안쪽 계층의 presentation import, 허용 목록 밖 기능 간 import, core·presentation의 features import, domain의 화면·플러그인 import, 자동 감지 domain 순수성, 영상 플러그인 위치 |
| dev_tools_build_flavor_rules | 개발자 도구 import·빌드 판정 위치, 운영 빌드 노출 |

예외는 각 테스트 파일 상단의 명시 목록에 이유 주석과 함께 둠.
- `trajectory_preset.dart`: 프리셋 고유 색 원본.

## 결정 기록

- 유리 값을 `BsColors`에서 `BsGlassStyle`로 이동: 라이트·다크를 한 묶음으로 정의하고, 같은 블러·채움·테두리 코드가 3곳(패널, 도구 버튼, 아이콘 버튼)에 복사돼 있었음.
- 그림자는 유리 바깥에만 그림: 투명한 유리 아래로 비쳐 탁해지는 문제.
- 반사광 그라데이션은 같은 색의 투명으로 사라짐: 검은 투명으로 보간하면 회색 띠가 생김.
- 하단 시트 `showBsBottomSheet`를 추가: 규칙이 `showModalBottomSheet`를 막으므로 대체 진입점이 필요(현재 사용 화면 없음).
- 유리 판은 Flutter 공식 흐림으로 구현 (#309): 비공식 패키지 liquid_glass_widgets는 전 버전이 Flutter 3.41 전용 API(`setImageSampler`의 `filterQuality`)를 써서 레포 Flutter 3.38.9(로컬·CI)에서 컴파일 불가.
- 유리 판 밝기 0.135배 (#309): 흰 영상 위에서도 보조 글자 대비 4.5 이상 (결과 #222222에서 4.6).

## 알려진 한계

- 라이트 테마 화면은 없음.
- iOS 투명도 줄이기 설정은 Flutter 3.38이 알려 주지 않아 유리 판 대체 조건에 없음 (고대비만 반영).
- 기능 코드의 아이콘은 Material `Icons.*`를 그대로 사용 (아이콘 래퍼 없음).
