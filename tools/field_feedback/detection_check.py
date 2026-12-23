"""검출 검증 한 번에: 작업 트리 lib 로 AOT 하네스 빌드 > 클립 목록 전부 분석 > 타구 있음·없음 묶음별 타구 수 > 수작업 정답과 선 비교
클립 영상은 레포 밖 fixtures 폴더에만 있고 목록(detection_clips.csv)은 파일 이름과 정답만 담음
사용: python3 tools/field_feedback/detection_check.py <결과 폴더> [--baseline <이전 결과 폴더>] [--workers 4]
환경: BALLPEN_FIXTURES (영상 폴더), FIELD_FEEDBACK_MODEL_PYTHON (reanalysis.py 와 같음)"""
from __future__ import annotations

import argparse
import csv
import json
import os
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import flight_check
import reanalysis

CLIP_LIST = Path(__file__).resolve().parent / "detection_clips.csv"
FIXTURES = Path(os.environ.get("BALLPEN_FIXTURES", str(Path.home() / "Desktop/Programming/project/ballpen-shot-fixtures")))
# fixtures 안에서 영상을 찾는 하위 폴더
VIDEO_DIRECTORIES = ("", "jp", "gphotos_jp", "own")
# 클립 목록 영상의 초당 프레임, 스윙 전 구간을 자를 때 임팩트 앞에 버리는 시간 (초)
FRAMES_PER_SECOND = 30
PRE_SWING_MARGIN_SECONDS = 1.0
# 정답 타구로 볼 임팩트 시각 차 (ms)
TRUTH_MATCH_TOLERANCE_MS = 500
# 클립 하나의 분석 시간 상한 (초), 모델 서버 스레드 수
CLIP_TIMEOUT_SECONDS = 1200
MODEL_THREAD_COUNT = 2
# 작업 트리 빌드의 하네스 캐시 이름
WORKING_TREE_KEY = "worktree"


def locate_video(file_name: str) -> Path | None:
    paths = (FIXTURES / directory / file_name for directory in VIDEO_DIRECTORIES)
    return next((path for path in paths if path.is_file()), None)


def find_video(file_name: str) -> Path:
    path = locate_video(file_name)
    if path is None:
        raise SystemExit(f"video not found under fixtures: {file_name}")
    return path


def check_videos_present(clips: list[dict[str, str]]) -> None:
    """분석 전 확인: 없는 영상 전부를 개수·이름으로 알리고 중단"""
    missing = sorted({clip["file"] for clip in clips if locate_video(clip["file"]) is None})
    if missing:
        names = "\n".join(f"  {name}" for name in missing)
        raise SystemExit(f"videos not found under fixtures: {len(missing)}\n{names}")


def read_clips() -> list[dict[str, str]]:
    with CLIP_LIST.open(encoding="utf-8") as stream:
        return list(csv.DictReader(stream))


def cut_pre_swing(video_path: Path, impact_frame: int, output_path: Path) -> Path:
    """타구 영상 > 임팩트 앞까지만 자른 영상 (다시 인코딩하지 않음)"""
    if not output_path.is_file():
        seconds = impact_frame / FRAMES_PER_SECOND - PRE_SWING_MARGIN_SECONDS
        subprocess.run(
            ["ffmpeg", "-loglevel", "error", "-y", "-t", f"{seconds:.2f}", "-i", str(video_path), "-c", "copy", str(output_path)],
            check=True,
        )
    return output_path


def build_executable() -> Path:
    """작업 트리 lib > 하네스 새로 빌드 (이전 빌드는 지움)"""
    shutil.rmtree(reanalysis.CACHE_ROOT / f"harness_{WORKING_TREE_KEY}_reanalyze", ignore_errors=True)
    return reanalysis.prepare_harness(WORKING_TREE_KEY, reanalysis.REPOSITORY_ROOT)


def analyze_clip(executable: Path, output_directory: Path, clip: dict[str, str]) -> dict:
    """클립 1개 분석(빠름) > 타구 목록 (결과 파일이 있으면 다시 쓰지 않음)"""
    stem = f"{clip['group']}__{Path(clip['file']).stem}"
    output_path = output_directory / f"{stem}.json"
    if not output_path.is_file():
        video_path = find_video(clip["file"])
        if clip["group"] == "pre_swing":
            video_path = cut_pre_swing(video_path, int(clip["impact_frame"]), output_directory / f"{stem}{video_path.suffix}")
        model_server = reanalysis.build_model_server_command(reanalysis.REPOSITORY_ROOT, MODEL_THREAD_COUNT)
        with (output_directory / f"{stem}.log").open("w", encoding="utf-8") as log:
            subprocess.run(
                [str(executable), str(video_path), "fast", str(output_path)],
                env={**os.environ, "MODEL_SERVER": model_server},
                stdout=log, stderr=log, timeout=CLIP_TIMEOUT_SECONDS, check=True,
            )
    report = json.loads(output_path.read_text(encoding="utf-8"))
    return {**clip, "shots": report["confirmedShots"] + report["possibleShots"]}


def is_truth_found(result: dict) -> bool:
    truth_ms = int(result["impact_frame"]) * 1000 / FRAMES_PER_SECOND
    return any(abs(shot["impactMs"] - truth_ms) <= TRUTH_MATCH_TOLERANCE_MS for shot in result["shots"])


def to_shot_keys(shots: list[dict]) -> list[tuple]:
    return [(round(shot["impactMs"]), shot.get("kind"), shot.get("points")) for shot in shots]


def summarize(results: list[dict], baseline_directory: Path | None) -> str:
    """묶음별 클립 수·타구 수, 정답 타구 찾은 수, 이전 결과와 다른 클립"""
    lines: list[str] = []
    for group in ("known_shot", "no_shot", "pre_swing"):
        members = [result for result in results if result["group"] == group]
        line = f"{group}: clips={len(members)} shots={sum(len(result['shots']) for result in members)}"
        if group == "known_shot":
            line += f" truthFound={sum(is_truth_found(result) for result in members)}"
        lines.append(line)
    if baseline_directory is None:
        return "\n".join(lines)
    for result in results:
        name = f"{result['group']}__{Path(result['file']).stem}"
        previous = json.loads((baseline_directory / f"{name}.json").read_text(encoding="utf-8"))
        previous_shots = previous["confirmedShots"] + previous["possibleShots"]
        if to_shot_keys(previous_shots) != to_shot_keys(result["shots"]):
            lines.append(f"changed {name}: {len(previous_shots)} -> {len(result['shots'])}")
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("output_directory", type=Path)
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--workers", type=int, default=4)
    arguments = parser.parse_args()
    arguments.output_directory.mkdir(parents=True, exist_ok=True)
    clips = read_clips()
    check_videos_present(clips)
    executable = build_executable()
    with ThreadPoolExecutor(arguments.workers) as pool:
        results = list(pool.map(lambda clip: analyze_clip(executable, arguments.output_directory, clip), clips))
    print(summarize(results, arguments.baseline))
    # 선이 실제 공을 따라가는지 (#668): known_shot 결과 재사용
    flight_summary, is_passed = flight_check.check_flights(
        results, FIXTURES, find_video, arguments.output_directory / "flight_gt.json")
    print(flight_summary)
    if not is_passed:
        sys.exit(1)


if __name__ == "__main__":
    main()
