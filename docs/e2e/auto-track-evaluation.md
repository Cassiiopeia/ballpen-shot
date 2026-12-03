# 자동 감지 평가

감지 로직을 바꾸면 정답 영상 전체를 돌려 직전 결과와 비교한다. 개발 컴퓨터 전용(ffmpeg, Flutter).
영상과 결과는 레포 밖 `ballpen-shot-fixtures`에만 둔다.

## 실행

```bash
dart tool/eval/evaluate.dart                      # 전체 실행 > results/<날짜_시각>_<브랜치>.md
dart tool/eval/evaluate.dart run --filter 125014  # 파일명 부분 일치만 (다음 비교의 기준이 되지 않음)
dart tool/eval/evaluate.dart run --baseline <결과.md>   # 비교 기준 지정
dart tool/eval/evaluate.dart compare <기준.md> <대상.md> # 다시 돌리지 않고 비교
```

- 폴더 위치: `--fixtures <폴더>` 또는 `AUTO_TRACK_REAL_VIDEO_DIRECTORY` (기본 `~/Desktop/Programming/project/ballpen-shot-fixtures`)
- 조건: `AUTO_TRACK_AUDIO_CONDITIONS`, `AUTO_TRACK_JPEG`, `AUTO_TRACK_FRAME_OFFSET`. 조건이 같은 결과끼리만 비교
- 종료 코드: 0 통과, 1 회귀, 2 실행 실패
- 회귀: 맞는 확정 감소, 오검출(정답이 아닌 확정) 증가, 같은 정답의 임팩트 프레임 오차 증가, 영상 빠짐
- 기준은 직전 전체 실행이다. 회귀가 난 뒤 다시 돌리면 그 회귀 결과가 기준이 되므로, 고친 것은 `--baseline <회귀 전 결과>`로 확인

## 영상 추가와 정답 표시

1. 영상을 fixtures 루트나 바로 아래 폴더에 넣고 그 폴더의 `labels.csv`에 한 줄 추가
   `file,impact_frames,impact_seconds,certainty,note` (뒤 세 열은 생략 가능, 여러 타구는 공백 구분, 타구 없으면 비움, note에 쉼표 가능)
2. 임팩트 시각을 정할 때 프레임 시트를 본다 (`<fixtures>/sheets/`, 5x4칸, 칸별 프레임 번호는 터미널에 출력)

```bash
dart tool/eval/evaluate.dart sheet jp/<파일> --seconds 3.6  # 지정 시각 앞뒤
dart tool/eval/evaluate.dart sheet jp/<파일>                # 직전 결과의 정답·후보 시각 전부
```

- 영상 키는 `<정답 세트 폴더>/<파일>`, 루트 세트는 `./<파일>`
- `reference/` 폴더와 `ref_` 파일(남의 영상)은 평가에서 제외

## 공/디봇/헤드 혼동표

fixtures 아래 `piece_labels.csv`에 `truth`, `predicted` 열(값 예: ball, divot, head, other)이 있으면 결과 md에 혼동표를 채운다. 없으면 "라벨 없음".
