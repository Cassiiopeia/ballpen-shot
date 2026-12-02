# 편집기를 나가도 계속되는 자동 분석과 보관함 진행 표시

이슈: https://github.com/Cassiiopeia/ballpen-shot/issues/31
앞 단계: 분석 대기열(#40), [샷 보관함](2026-12-02-library-stage2-design.md)

## 의도

영상을 고르면 분석이 편집기와 무관하게 끝까지 돌고, 결과가 앱을 꺼도 남는다.
보관함 한 화면에서 무엇이 분석 중이고 결과가 어땠는지 보인다.

## 핵심 결정: 샷을 먼저 만든다

영상을 고르는 즉시 샷(영상 사본 + 미리보기 + 기본 스타일, 궤적 없음, 분석 기록 `pending`)을 만들고, 그 샷의 저장된 영상으로 대기열 작업을 넣는다.
분석이 끝나기 전에도 샷이 있으므로 격자 칸이 진행을 보여 주고, 타구를 못 찾거나 실패해도 영상은 남으며, 앱이 꺼져도 `pending` 샷을 보고 다시 예약할 수 있다.

## 상태 전이 (샷의 분석 기록)

```
(기록 없음) --영상 고름--> pending(시도 0)
pending --작업 시작--> pending(시도 +1)
pending --분석 끝--> finished(타구 수, 후보 수, 끝난 시각)
pending --분석 실패--> failed(실패 사유, 끝난 시각)
pending --분석 취소--> (기록 없음)
pending --앱 재시작, 시도 < 2--> 대기열 재예약
pending --앱 재시작, 시도 = 2--> failed(incompleteOperation)
```

## 저장·덮어쓰기 규칙

- 저장 경로는 `ShotRepository.updateShot(shotId, change)` 하나. 저장소가 줄 세운 순서 안에서 최신 샷을 읽어 `change`를 적용하므로 편집 저장과 분석 기록이 서로를 덮어쓰지 않는다
- 편집 화면 저장(`Shot.withUserEdit`): 편집 내용만 교체, 분석 기록 유지, 적용 대기 타구는 비움
- 분석 끝(`Shot.withAnalysisFinished`): 저장된 궤적이 없으면 확인된 타구를 궤적으로 기록(스타일·좌우 반전은 그대로), 저장된 궤적이 있으면 확인된 타구를 `pendingFlights`(적용 대기)로 보관
- 적용 대기 타구가 있는 샷을 열면 편집기가 "자동 궤적 적용" 알약으로 물음. 닫으면 버리고, 완료로 저장하면 비움

## 편집기 연결

- 영상 1개: 샷 만들기 > 대기열 맨 앞에 넣기 > 그 샷으로 편집기 진입. 분석은 대기열 작업
- 편집기는 `EditorSession.analysisLink`(진행 상황 구독 + 취소)로 작업을 따라가며 `AutoTrackNotifier`에 진행·결과·실패를 반영. 열려 있는 동안 끝나면 기존 규칙 그대로(점이 없으면 바로 적용, 있으면 알약으로 물음)
- 편집기를 닫으면 구독만 끊기고 작업은 계속됨
- 샷을 만들 수 없으면(저장 실패) 기존처럼 편집기 안에서 분석

## 계층

기능 간 의존 방향을 바꾸지 않는다. 대기열과 보관함을 함께 아는 곳은 `home`뿐이다.

```
home/application/background_analysis_coordinator.dart   샷 만들기 > 대기열, 작업 상태 > 분석 기록, 재예약, 삭제된 샷의 작업 정리
library/domain/shot_analysis.dart                       ShotAnalysis (분석 기록)
library/application/shot_analysis_recorder.dart         분석 기록 변경 (단일 저장 경로 사용)
library/application/shot_analysis_progress.dart         샷별 진행률 (coordinator가 채우고 격자 칸이 읽음)
editor/application/editor_analysis_link.dart            편집기가 화면 밖 분석을 구독하는 연결
editor/application/auto_track_flight_mapper.dart        자동 감지 타구 <-> 저장하는 타구
analysis_queue: AnalysisJob.shotId, enqueueForShot, removeShotJobs
```

## 저장 형식 (색인 스키마 3)

샷마다 `analysis` 객체 추가: `status`, `attemptCount`, `confirmedShotCount`, `possibleShotCount`, `completedAt`, `failureReason`, `pendingFlights`.
`analysis`가 없거나 읽을 수 없는 샷(스키마 1, 2)은 분석 기록 없음으로 읽는다. 이전 버전 앱은 모르는 키를 무시한다.

## 격자 칸과 대기열 패널의 역할

- 격자 칸(샷이 된 영상): 대기 / 진행률 원 + 백분율 / 후보 n / 못 찾음 / 분석 실패 / 적용 대기 딱지. 타구를 찾으면 딱지 없이 궤적이 그려진 그림으로 전환
- 대기열 패널: 샷으로 저장하지 못한 영상만 표시 (저장 실패 시의 대비 경로, 평소에는 보이지 않음)

## 하지 않는 것

앱이 꺼진 동안의 분석(OS 백그라운드 작업), 편집기 "다시 분석"의 대기열 이전, 후보(확정되지 않은 타구) 저장, 웹 저장·자동 분석, 분석 완료 알림.
