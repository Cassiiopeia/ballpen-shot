# 분석 판단값 구조화·영속 저장 (#69)

설계 확정: 이슈 #69 12-03 댓글. 이 문서는 구현 범위와 계층 배치만 적는다.

## 문제

- 판단값이 진단 요약 문자열(`DiagnosticSummaryLog`) 한 줄에 몰려 있어 300자 제한에 잘리면 판정이 `-`로 보인다
- 판단값이 메모리에만 있어 앱을 다시 켜거나 저장된 샷을 열면 디버그 패널이 비어 있다
- 방향 판정 값(궤적 방향 꺾임)이 건전성 이상 문구 안에 섞여 있다

## 결정

| 항목 | 결정 |
|---|---|
| 원본 | 구조화 값 `AnalysisJudgement`(분석 한 건)·`AnalysisCandidateJudgement`(후보 한 건), `auto_track/domain` |
| 텍스트 요약 | 구조화 값에서 생성 (`AnalysisJudgementFormatter`), 후보는 여러 줄로 나눠 300자 제한에 판정이 잘리지 않음 |
| 저장 위치 | 샷 폴더 `shots/<샷id>.analysis.json` (색인 index.json에는 넣지 않음, 형식 판 `formatVersion`) |
| 저장 시점 | 대기열 작업이 끝남·실패로 바뀔 때 보관함 연결(home)이 저장 |
| 하위 호환 | 파일이 없는 옛 샷은 판단값 없음, 빠진·깨진 값은 기본값으로 읽음 |
| 삭제 | 샷 삭제 때 영상·미리보기와 함께 지움 |
| 읽는 곳 | 편집 화면 분석 판단 패널, 개발자 도구 분석 탭, 현장 피드백 debug.json |

## 계층 배치 (기능 간 의존 규칙 유지)

- `auto_track`: 구조화 값, 텍스트 변환, 메모리 최근 판단값(`AnalysisJudgementLog`)
- `library`: 판단값 JSON 파일 읽기·쓰기 (`ShotRepository.saveAnalysisJudgement`·`loadAnalysisJudgement`, auto_track 타입은 모름)
- `analysis_queue`: 끝난 작업의 판단값 (`AnalysisJob.analysisJudgement`)
- `home`: 작업 상태 > 샷 기록 반영 (`ShotAnalysisJobRecorder`, 판단값 저장 포함)
- `editor`: 편집 중 영상의 판단값 (`editorAnalysisJudgementProvider`, 메모리 우선 > 샷 파일)

## 하지 않는 것

- 설정 화면 의견 보내기 메일 진단은 메모리 요약만 씀 (settings는 library에 의존할 수 없음). 요약 줄이 나뉘어 판정은 잘리지 않음
- 색인 스키마 변경, 서버 수집 형식 변경
