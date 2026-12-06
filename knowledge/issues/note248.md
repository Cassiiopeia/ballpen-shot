---
title: "테스트 빌드 진단 자동 전송: 비정상 종료·분석 실패 (#248)"
tags: [flutter, field-feedback, server, test-build]
---

## 결정
- 테스트 빌드 전용으로 진단 묶음(debug.json·note.json, 영상 제외)을 자동 전송: 직전 비정상 종료는 다음 실행 때 `auto_crash`, 분석 실패(대기열 작업 실패·편집기 분석 실패·재시도 소진)는 그 자리에서 `auto_failure`
- 비정상 판정: crash·lowMemory·lowMemoryLikely, 분석 중 표식 남음 또는 최근 분석 끝 기록 없음. 앱 업데이트·사용자 종료는 정상
- 서버 세션 `kind` 3종(manual 기본, auto_crash, auto_failure)을 계약 JSON에 추가, 영상 생략은 자동 전송 종류만 허용
- `server_deploy.py` 폴더 준비·코드 교체를 sudo 로 (#230)

## 이유
- 실기기 문제(연속 분석 실패, 메모리 종료)가 사용자가 의견 보내기를 누르지 않으면 기록이 남지 않았음
- 보내기 전에 먼저 저장: 비정상 종료 직후 실행도 메모리 압박으로 다시 꺼질 수 있음
- 영상 제외: 자동으로 수백 MB 를 올리면 데이터·NAS 용량 소모

## 검증
- 서버 배포 후 실측: health 200, 영상 없는 auto_crash 접수, 영상 없는 manual 400, 잘못된 kind 400
- flutter test 전체 통과(시험 수 그대로, 보내기 실패 표에 행 4개), 서버 pytest 40, 도구 pytest 12
- 배포 v0.39.0 (빌드 62)

## 주의
- 종류 추가는 계약 `field_feedback_contract.json` 의 acceptedKinds·videoOptionalKinds 부터 (서버 상수·Dart 시험 계약이 같이 읽음)
- 실행당 분석 실패 전송 10건 상한: 올리면 서버 시간당 묶음 한도를 자동 전송이 다 써 의견 보내기가 막힐 수 있음
- 같은 사건 판별 열쇠는 직전 프로세스 지문(종료·생명주기 시각, 최근 분석 id·저장 시각, 마지막 로그 줄)

## 후속
- 실기기에서 강제 종료 > 재실행 시 자동:종료 1건, 오프라인 재전송 확인
- 확인용 deploy-check 세션 NAS 정리
