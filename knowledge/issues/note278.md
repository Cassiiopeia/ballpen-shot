---
title: "Play 스토어 빌드에 앱 밖 분석 포그라운드 서비스 복원 (#278)"
tags: [flutter, android, play-store, deploy]
capture_mode: "issue-end"
captured_by: "pro-brain"
project: "ballpen-shot"
issue: 278
issue_url: "https://github.com/Cassiiopeia/ballpen-shot/issues/278"
pr: 279
merge_commit: "340a9000788c214bb46a90e38b0374c3ade1e665"
app_version: "0.43.0"
build_number: 68
---

## 결정
- #269에서 Play 스토어 빌드(AAB)만 뺐던 FOREGROUND_SERVICE 권한 3개와 `AnalysisContinuationService` 선언을 다시 넣음 (결정 기록 `docs/architecture/decisions/2026-12-06-play-store-build-without-foreground-service.md`의 되돌리는 절차대로)
- Play Console 앱 콘텐츠 「포그라운드 서비스 권한」 선언: DATA_SYNC(로컬 처리 > 기타)·MEDIA_PROCESSING(기타), 두 유형 모두 같은 시연 영상 링크 + 사용 설명(사용자가 시작한 분석, 앱을 나가거나 화면을 꺼도 진행 알림과 함께 기기 안에서 마무리)
- 0.43.0 (68) 비공개 테스트(Alpha) 제출 21:50 > 22:07 KST 게시, 국가 178개, 규랩스 테스터 목록 유지

## 이유
- 비공개 테스트 검토를 먼저 받으려고 권한을 잠시 뺐고(#269), 시연 영상이 준비돼 원래 동작(앱 밖에서도 분석 계속)으로 되돌림

## 주의
- FGS 권한이 든 AAB를 Console 선언 저장 전에 올리면 Play API가 `You must let us know whether your app uses any Foreground Service permissions`로 거부함 (v0.43.0 배포 run 47650131539). 선언을 먼저 저장하고 업로드
- 선언 페이지 맨 위 「앱에서 사용하는 선언되지 않은 포그라운드 서비스 권한은 다음과 같습니다」 목록은 번들 권한을 나열하는 고정 머리글. 실제 판정은 앱 콘텐츠 「주의 필요」 탭(비어 있어야 함)과 입력값(유형 체크·영상 링크·설명)으로
- 시연 영상은 YouTube 일부 공개 `sUbXF52k6jA`. 선언이 이 링크를 참조하므로 비공개로 바꾸거나 지우지 않음
- 권한을 다시 빼거나 서비스 유형을 바꾸면 선언도 같이 갱신해야 함

## 검증
- Console 읽기 전용 확인(2026-12-06 22:40): 주의 필요 0건, 조치됨 「포그라운드 서비스 권한」 12-06 수정, 입력값 확인, Alpha 68 「선택한 테스터에게 제공됩니다」 (#278 댓글 캡처)

## 후속
- 다음 배포(12-09 예정)에서 Play 자동 업로드 통과와 Alpha 자동 승급(#277) 확인
