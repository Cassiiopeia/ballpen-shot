# 결정 기록: Play 스토어 빌드에서 앱 밖 분석 포그라운드 서비스를 뺀다 (#269)

- 날짜: 2026-12-06
- 상태: 종료 (#278에서 Play 스토어 빌드에 포그라운드 서비스 복원)
- 관련: #152 (앱 밖 분석), #269, #278

## 배경

- Play가 포그라운드 서비스 권한(mediaProcessing, dataSync) 선언에 시연 영상을 요구 > 비공개 테스트 검토 제출 막힘
- Android 빌드 2갈래: Play = deploy 워크플로 `flutter build appbundle`(AAB), Firebase = `flutter build apk`(deploy 배포 APK, 테스트 APK)

## 결정

1. 판정 원본 한 곳: `android/app/build.gradle.kts` `isPlayStoreBundleBuild` (Gradle 작업 이름에 bundle 포함 = AAB)
2. AAB release 만 `android/app/src/playStoreBundle/AndroidManifest.xml` 덧씌움 > 권한 FOREGROUND_SERVICE 3개·`AnalysisContinuationService` 제거
3. 런타임은 최종 매니페스트를 읽음 (`AnalysisContinuationService.isDeclared`) > 서비스가 없으면 시작 `unavailable`, 끝내기 건너뜀 > 앱 안 분석(앱을 나가면 대기열 멈춤, 돌아오면 재개)
4. 유지: POST_NOTIFICATIONS, WAKE_LOCK (Play 선언·영상 대상 아닌 일반 권한, 덧씌움은 Play가 요구하는 것만)
   - Play 빌드에서는 둘 다 사실상 안 쓰임: WAKE_LOCK 은 서비스 안에서만, 완료 알림은 앱이 뒤에 있을 때 묶음이 끝나야 뜨는데 서비스가 없으면 뒤로 가는 즉시 대기열이 멈춤
   - 남는 점: 긴 분석 때 알림 권한 시트·설정 "분석 완료 알림" 줄은 Play 빌드에도 보임 (후속 판단)
5. iOS, Firebase APK 는 그대로

## 다시 넣는 절차 (#278에서 1~3 완료)

1. `build.gradle.kts` 의 `isPlayStoreBundleBuild` 선언과 `sourceSets` 덧씌움 블록 삭제
2. `android/app/src/playStoreBundle/` 폴더 삭제 (`isDeclared` 가드는 그대로 둬도 됨)
3. Play Console 앱 콘텐츠 > 포그라운드 서비스 권한 선언 + 시연 영상 제출

## 복원 결과 (#278)

- 시연 영상 준비 > 위 절차 1~3 적용, 모든 Android 빌드(AAB, APK)가 같은 매니페스트로 앱 밖 분석
- `isDeclared` 가드 유지: 다시 뺄 일이 생기면 덧씌움 매니페스트만 되살리면 런타임은 그대로 앱 안 분석으로 진행
- 다시 빼야 하면 #269 커밋(326f0cb)의 `build.gradle.kts` 판정·`sourceSets` 블록과 `src/playStoreBundle/AndroidManifest.xml` 을 되살림
