# 다른 앱 공유 시트에서 영상 받기 (#332)

## 범위

- Android: 구글 포토, 갤러리 등의 공유 목록에 볼핀샷. `video/*` 한 개·여러 개. 권한 추가 없음
- iOS: main 에 없음. 서명 준비(아래)가 끝난 뒤 별도 브랜치에서 병합

## Android 구조

`ShareReceiverActivity`(화면 없음) > `MainActivity` > `SharedVideoChannel`(`SharedVideoCopier`로 앱 캐시에 복사) > Dart `SharedVideoInbox` > `SharedVideoHost` > 홈의 새 영상 가져오기 흐름

- 창구를 따로 둔 이유: `MainActivity`(singleTop, taskAffinity 없음)가 직접 받으면 보낸 앱의 작업 위에 두 번째 화면·엔진이 생김. `singleTask` 변경은 파일 고르기 창을 닫는 등 기존 동작이 달라져 제외
- 패키지(공유 수신 플러그인)를 쓰지 않은 이유: 채널 하나로 충분하고 복사·진행률·거절 판정을 직접 정해야 함
- 복사본: `cacheDir/shared_videos`, 하루 지난 것은 다음 공유 때 삭제

## 동작

| 상황 | 처리 |
|---|---|
| 한 개, 홈 | 영상 고르기와 같은 흐름(샷 생성 > 편집 화면). 분석은 대기 줄 끝 |
| 여러 개 | 보관함 + 분석 대기열 |
| 설정·편집 화면(저장 안 한 변경 없음) | 닫고 열기 |
| 저장 안 한 편집, 영상 저장 중, 다른 영상 여는 중 | 보관함에만 담고 안내 한 줄 |
| 영상 아님 | 공유 목록에 안 뜸. 섞여 오면 거절 안내 |
| 복사 실패 | 안내 한 줄 |

## iOS (브랜치 `20261208_#332_iOS_공유_확장_서명_준비_대기`, 서명 준비 전 병합 금지)

`ShareExtension` > App Group 보관함에 복사 > `ballpenshot://` 로 앱 열기 > `Runner/SharedVideoChannel.swift` > Android 와 같은 Dart 흐름

배포 서명이 수동이라 아래를 사람이 먼저 끝내야 함 (팀 CUK22HY6YC)

1. Identifiers > App Groups: `group.kr.suhsaechan.ballpenShot` 등록
2. App ID `kr.suhsaechan.ballpenShot`: App Groups 켜고 위 그룹 지정
3. App ID `kr.suhsaechan.ballpenShot.ShareExtension` 새로 등록, App Groups 켜고 같은 그룹 지정
4. Profiles: `Ballpen Shot AppStore` 다시 만들기(같은 이름), `Ballpen Shot Share AppStore` 새로 만들기 (App Store Connect 배포용, 같은 배포 인증서)
5. GitHub Actions secret: `APPLE_PROVISIONING_PROFILE_BASE64` 교체, `APPLE_EXTENSION_PROVISIONING_PROFILE_BASE64` 추가
6. 브랜치를 main 최신으로 맞춘 뒤 `@projectops app build` 로 TestFlight 확인 > 병합

확인 필요: 확장에서 앱 열기는 응답자 사슬 방식(공식 API 아님). 실기기에서 안 열리면 앱을 직접 열 때 가져옴
