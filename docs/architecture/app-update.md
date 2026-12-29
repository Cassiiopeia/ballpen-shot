# 새 버전 안내 (#1045)

코드: `lib/features/app_update/`

## 언제 띄우나
- 스토어에서 지금 받을 수 있는 새 판이 있을 때 (iOS: App Store 공개 조회, Android: Play 앱 내 업데이트)
- 디버그·테스트·TestFlight 빌드, 오프라인·조회 실패: 띄우지 않음
- 가져오기·분석·영상 저장 중: 띄우지 않고 다시 시작도 하지 않음
- "나중에" 뒤 3일은 새 판이 나와도 쉼, 새로 설치·업데이트한 뒤 24시간도 쉼 (필수 안내는 예외)

## 화면
- 어둠 속 골프공을 빛이 한 번 훑고 멈추는 2.8초 영상 (`tool/update_ball_scene.py` 렌더). 동작 줄이기·재생 실패: 마지막 장면 그림
- 문구 고정: 새 버전이 나왔어요 / 최적화된 최신 버전을 다운받으세요 / 업데이트 · 나중에

## app_update.json (레포 루트, 앱이 main 에서 읽음)
| 키 | 뜻 |
|---|---|
| `minimumSupportedVersion` | iOS 필수 버전 이름 (예: `"0.90.0"`) |
| `minimumSupportedAndroidVersionCode` | Android 필수 versionCode |

- **필수 값은 기본 `null`. 켜는 것은 소유자 승인 사항**
- 그 판이 스토어에 공개된 것을 앱이 확인했을 때만 적용, 형식 오류·공개판보다 높은 값·오프라인은 일반 안내
- 필수여도 기존 샷 보기·내보내기와 진행 중인 분석·저장은 막지 않음 (새 영상 분석만 미룸)
- CI `PROJECT-APP-UPDATE-POLICY-CHECK`: iOS 값은 App Store 공개판, Android 값은 `version.yml` 의 `version_code` 를 넘으면 실패

## 요청에 실리는 것
- App Store 조회: 앱 식별자, 국가(kr)
- GitHub 원본(`app_update.json`): 주소만. 토큰·쿠키·기기 식별자 없음
- 요청마다 5초 제한, 원본은 하루 한 번 저장본 사용
