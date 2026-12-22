# 개발자 도구로 시뮬레이터 E2E 돌리기 (#89)

테스트 빌드에서만 뜨는 화면 가장자리 손잡이(렌치 아이콘, 끌어서 높이·좌우 바꿈)로 파일 선택 창 없이 영상을 열고, 분석 결과와 로그를 복사해 확인한다.

## 도구가 켜지는 조건

| 빌드 | 도구 |
|---|---|
| 스토어 빌드 (release 프로파일) | 상수 판정으로 코드까지 빠짐, 항상 꺼짐 |
| 테스트 APK·테스트 TestFlight (test 프로파일) | 켜짐 (`APP_FLAVOR=dev` + `APP_SHOW_DEV_TOOLS=true`) |
| 로컬 디버그 실행 | 켜려면 `flutter run --dart-define=APP_SHOW_DEV_TOOLS=true` |

- 판정 원본: `lib/core/config/app_build_flavor.dart`, 프로파일 원본: `.github/config/build-profile.json`
- 규칙 테스트: `test/architecture/dev_tools_build_flavor_rules_test.dart` (도구 코드는 상수 판정 밖에서 참조 금지)

## 절차

1. 영상 넣기: 앱 문서 폴더의 `e2e_inputs/` 에 mp4·mov·m4v 를 넣는다 (영상은 레포 밖 `ballpen-shot-fixtures` 에서 가져옴, 레포에 커밋 금지)
   - iOS 시뮬레이터: `xcrun simctl get_app_container booted <번들ID> data` 아래 `Documents/e2e_inputs/` 로 복사 (번들 ID 는 `ios/Runner.xcodeproj` 기준)
   - Android: `adb push 영상.mp4 /data/data/<패키지>/app_flutter/e2e_inputs/` (디버그·`run-as` 가능한 빌드)
2. 앱 실행 (`/pro-launch` 사용). 왼쪽 위 아래쪽에 렌치 버튼이 보이는지 확인
3. 버튼 > `E2E` 탭 > `입력 영상` 목록에서 영상 누르기 > 샷으로 저장되고 편집 화면이 열림
4. 분석이 끝날 때까지 기다림 (진행 상태는 편집 화면 표시)
5. 버튼 > `분석` 탭 > `마지막 분석 판단값` 확인 > `판단값 복사`
6. 필요하면 `진단` 탭 > `상태 전체 복사` (보관함 샷 수, 색인 스키마, 분석 대기열, 최근 분석 요약 JSON), 로그 범위(전체·자동 감지·오류)·검색 후 `로그 복사` 또는 `파일 공유하기`

## 탭별 기능

- 진단: 빌드 줄(앱 버전·빌드 종류·기기), 상태 전체 JSON 복사, 로그 보기·복사·파일 공유하기
- 분석: 영상 위 표시 켬·끔 (추적 점, 예측 창, 타구 분류를 영상 위에 표시), 마지막 분석 판단값 복사, 현재 영상 다시 분석, 진단 JSON 공유하기
- E2E: 입력 영상 열기, 보관함 비우기, 앱 비정상 종료(크래시 보고 #491 확인용, `종료` 구역 `앱 비정상 종료` > 확인 > 몇 초 뒤 네이티브 abort > 다시 켜면 `보고서 보내기` 시트), 예시 샷 5종 채우기(분석 중·완료·못 찾음·실패·적용 대기, 입력 영상 첫 번째 복사), 분석 결과 강제(첫 타구 시각 + 타구 수), 재생 위치 지정(열린 편집 화면 영상을 `0:00`·`0:02`·`0:05`·`0:08` 로 이동), 애니메이션 끄기, 화면 이름 복사
- 상황: 처음 실행 상태, 샷 저장 실패, 분석 실패, 느린 기기(분석 시작 8초 지연)
  - 값은 메모리에만 있고 앱을 다시 켜면 모두 해제, 켜져 있으면 손잡이 아이콘이 빨강
  - 강제 결과·분석 실패·느린 기기는 분석 서비스, 처음 실행·샷 저장 실패는 샷 저장소에 덮개를 씌워 반영 (`lib/main.dart` 에서 provider 교체)

## 화면 요소 이름 (Maestro·시뮬레이터 조작용)

버튼은 `BsPressable` 의 Semantics 라벨로 찾는다: `개발자 도구`, 탭 `진단`·`분석`·`E2E`·`상황`, 토글 `영상 위 표시`·`애니메이션 끄기` 등 화면에 보이는 글자가 곧 라벨이다.

- 이름 점검: `E2E` 탭 > `화면 이름 복사` 를 누르면 시트가 닫히고 아래 화면에서 누를 수 있는 요소 목록이 클립보드에 복사된다 (머리 줄 `screen elements: N, unnamed: M`, 요소마다 `이름 [값] (tap, longPress, adjust, text)`, 이름 없는 요소는 `(이름 없음)`). 요약은 로그(`dev e2e`)에도 남는다
- 규칙으로 강제: `docs/architecture/rules/no-unnamed-tap-target.rule` 이 화면 코드의 이름 없는 누름 위젯(`InkWell`·`IconButton`·`GestureDetector(onTap:)` 등)을 막는다. 누름은 Semantics 이름이 필수인 `BsPressable` 계열만 쓴다
- 이름이 없는 곳: 편집 화면 영상 위 점 찍기·점 끌기는 좌표로 받는 캔버스라 이름이 없다. Maestro 에서는 좌표(`point: 50%,40%`)로 누른다

## 알려진 한계

- Maestro 로 이름 누르기 실행 확인은 아직 없음 (시뮬레이터에서 `개발자 도구` > `E2E` > `0:02` 순서로 확인 예정)
- 실기기·시뮬레이터에서의 동작 확인은 테스트 빌드 설치 후 사람이 확인

## 광고·등급 (상황 탭 > 광고)

| 식별자 | 하는 일 |
|---|---|
| dev.ads.pro | PRO 흉내 (광고 없음, 메모리만) |
| dev.ads.unavailable | 광고를 못 받은 상태 흉내 |
| dev.ads.show.save / return / optin | 시험 광고를 바로 받아서 띄움 |
| dev.ads.saved | 저장 1번 한 상태 (다음 저장에 광고 안내) |
| dev.ads.reset | 광고 기록 초기화 (첫 저장 광고 없음) |
| dev.ads.copy | 등급·광고 기록을 글자로 복사 |

디버그·테스트 빌드는 Google 시험 광고 ID만 씀 (`lib/core/config/ad_unit_ids.dart`).
