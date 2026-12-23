# 현장 피드백 에이전트 도구 (#184)

NAS 에 올라온 현장 피드백 세션을 보고, 받고, PC 에서 같은 버전·같은 방식으로 다시 분석해 앱 결과와 비교한다.
서버 설명은 `server/field_feedback/README.md`.

## 준비

- NAS 접속: projectops 저장 자격 `synology-chan4760` (pro-ssh 와 같은 값). 주소·비밀번호는 출력하지 않는다
  - 다른 자격·폴더: 환경변수 `FIELD_FEEDBACK_NAS_CRED`, `FIELD_FEEDBACK_NAS_ROOT`
- `sshpass`, `scp` (시놀로지는 `scp -O` 원래 방식으로 받음)
- 재분석: `dart`, `ffmpeg`, onnxruntime·numpy 가 있는 파이썬 (`FIELD_FEEDBACK_MODEL_PYTHON`, 기본 `ballpen-shot-fixtures/roi_prototype/.venv`)
- 이슈 대체 생성: projectops GitHub PAT (`~/.projectops/config/config.json`, CLI 가 알아서 읽음)

## 명령

```bash
T=tools/field_feedback/field_feedback.py

python3 $T list [--days 7] [--json]          # 세션 목록: 경로, 방식, 묶음 도착, 판(v1, v2 ...), 이벤트 수, 마지막 이벤트, 영상 크기, 이슈
                                              # 재전송된 세션은 판마다 한 줄 더 (번호, 받은 시각, 메모 앞부분, 마지막이 최신)
python3 $T tail <세션id> [--follow]           # 진행 이벤트 보기 (--follow: 분석 중 세션을 Ctrl-C 까지 따라 읽기)
python3 $T fetch <세션id> [--dest DIR] [--without-video] [--version N | --all-versions]
                                              # 세션 파일 받기 > /tmp/ballpen_field_feedback/<날짜>_<시각>_<기기>_<id>/ (루트 = 최신 판)
                                              # 재전송된 세션의 이전 판은 --version N(1개) / --all-versions 일 때 <받은 폴더>/versions/v<N>_<시각>/ 에 debug.json·note.json
python3 $T reanalyze <받은 폴더> [--commit SHA] [--threads N]
                                              # 세션의 app.commit·mode 그대로 PC AOT 하네스 재분석 > pc_result.json + 비교표
python3 $T compare <받은 폴더>                 # debug.json <-> pc_result.json 비교표만
python3 $T head-speed --list <목록> --video-root <폴더> --output <결과 폴더> [--commit SHA] [--mode fast] [--jobs 3] [--threads 4]
                                              # 선 머리 화면 속도 검사 (#133): 영상별 JSON(타구·점·프레임별 속도·급변) + summary.md
                                              # 같은 결과 폴더로 다시 실행하면 끝난 영상은 건너뜀, --summary-only 는 요약만 다시 씀
python3 $T create-issues [--days 7] [--apply] # 묶음 도착·이슈 없는 세션 > 이슈 생성 (서버 이슈 생성이 꺼졌을 때 대체 경로)
python3 $T deploy-server                      # 서버 배포
python3 $T rotate-token [--keep-previous]     # 앱 토큰 교체 > ~/.projectops/field_feedback_token
```

## 재분석 방식

1. `session.json` 의 `app.commit` 소스를 `git archive` 로 꺼냄 (`lib`, `assets/models`, 하네스 시험 소스 2개). 작업 트리·worktree 는 건드리지 않음
2. `aot_harness/` 사본에 lib 복사 > `dart:ui`·`flutter/foundation`·`flutter/services` import 만 shim 으로 바꿈 (계산 코드는 그대로)
3. `dart compile exe bin/reanalyze.dart` (커밋별 1회, 캐시 `/tmp/ballpen_field_feedback/cache`, `FIELD_FEEDBACK_CACHE`)
4. `quickest` 는 규칙 분석만, `fast`·`best` 는 `ort_server.py`(앱과 같은 에셋, 히트맵 시드 3개 평균)로 학습 모델 경로
5. 비교표: 단계별 ms, 확정·후보 타구 임팩트 시각 (34ms 안이면 같은 타구)

## 선 머리 화면 속도 검사 (#133)

- 진입점 `aot_harness/bin/head_speed.dart`: 커밋 lib 로 분석 > 타구마다 편집기와 같은 `BallFlight` > 프레임마다 머리 위치(카메라 움직임 반영, 짧은 변 1080 기준 px)
- 판정 기준 원본: `tool/eval/trajectory_head_speed_check.dart` (작업 트리에서 복사, flutter test 표 `test/tool/eval_report_test.dart` 와 공용)
  - 급변: 인접 프레임 속도비 > 1.5 (두 프레임 모두 1px 미만이면 제외), 재가속: 발사 직후 뒤 > 화면 최고점 사이 최저 속도 대비 > 1.5
  - 위치: launch(임팩트 뒤 6번째 이동까지, 기록만 하고 합격 판정에서 뺌), seam(외삽 시작·가상 구간 경계 앞뒤 2프레임), virtualSpan, extrapolatedTail, observed
  - 발사 직후 6이동 근거: 멀어지는 공의 인접비 상한 (r+1)/(r-1)+1, 잡음 없는 원근 비행 합성 30~240fps 최대 위반 이동 5
- 결과는 레포 밖 fixtures `results/head_speed/` 아래에 둔다

- 세션 커밋이 로컬에 없으면 `git fetch origin` 후 다시 실행
- 커밋의 lib 가 shim 에 없는 flutter API 를 쓰면 컴파일이 실패한다. `aot_harness/shim/` 에 필요한 것만 더한다
- `AnalysisAccuracyMode` 가 없는 옛 커밋(v0.34.0 이전)은 `--commit` 으로 새 커밋을 지정한다

## 검출 검증 (#515)

```bash
python3 tools/field_feedback/detection_check.py /tmp/detect_main
python3 tools/field_feedback/detection_check.py /tmp/detect_change --baseline /tmp/detect_main
```

- 작업 트리 `lib` 를 AOT 하네스로 빌드해 `detection_clips.csv` 의 클립을 빠름 방식으로 분석
- 목록의 영상이 하나라도 없으면 분석 전에 없는 개수와 파일 이름을 모두 출력하고 중단
- 묶음: `known_shot` 정답 타구 50, `no_shot` 타구 없는 클립 21, `pre_swing` 타구 클립의 임팩트 1초 전까지 57
- 목록에는 파일 이름·묶음·임팩트 프레임만. 영상은 레포 밖 fixtures (`BALLPEN_FIXTURES`), 결과 폴더도 레포 밖
- `--baseline` 은 타구 시각·종류·점이 하나라도 다른 클립을 출력
- 선-공 비교(`flight_check.py`): fixtures `flight_gt/flight_points.csv` 의 영상(known_shot 결과 재사용)에서 고른 점이 정답 32px 안에 80% 이상이면 "공을 따라감"
  - 원본 라벨·수정 라벨(`flight_gt/corrections/label_overrides.csv`, 원본은 덮지 않음) 수치를 둘 다 출력, 영상별 값은 `<결과 폴더>/flight_gt.json`
  - 실패(종료 코드 1): 수정 라벨 기준 따라간 영상 26 미만, 또는 `flight_follow_baseline.txt` 영상이 하나라도 공을 놓침

## 이슈 대체 경로

서버 이슈 생성은 전용 fine-grained PAT 가 NAS `config/github.env` 에 있을 때만 켜진다. 꺼져 있으면 묶음 응답이 `issue_status: disabled` 이고,
`create-issues --apply` 가 같은 제목·본문(서버 `app/issue_body.py` 공통)으로 이슈를 만든 뒤 NAS 세션 폴더에 `issue.json` 을 써서 중복 생성을 막는다.
먼저 `--apply` 없이 미리보기로 확인한다.

## 시험

```bash
python3 -m pytest -q tools/field_feedback/tests
```
