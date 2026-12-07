"""선 머리 화면 속도 일괄 검사 (#133): 영상 목록 > AOT 하네스 head_speed(커밋 lib, 앱과 같은 분석 방식) 병렬 실행 > 영상별 JSON + 요약 md
급변·재가속 기준은 tool/eval/trajectory_head_speed_check.dart 한 곳 (이 파일은 실행·집계만)"""
from __future__ import annotations

import json
import os
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Any

from reanalysis import REPOSITORY_ROOT, build_model_server_command, export_source, prepare_harness

HARNESS_ENTRY = "head_speed"
SUMMARY_FILE_NAME = "summary.md"
# 요약 표에 이벤트를 적는 최대 타구 수 (나머지는 JSON 에 있음)
MAX_LISTED_SHOTS = 40


def resolve_commit(commit: str | None) -> str:
    """커밋 이름(기본 HEAD) > 짧은 SHA"""
    return subprocess.run(
        ["git", "-C", str(REPOSITORY_ROOT), "rev-parse", "--short", commit or "HEAD"],
        capture_output=True, check=True, text=True,
    ).stdout.strip()


def read_video_paths(list_file: Path | None, video_root: Path | None, videos: list[str]) -> list[Path]:
    """목록 파일(한 줄 한 영상, 상대 경로는 video_root 기준) + 직접 준 경로 > 영상 경로"""
    names = [line.strip() for line in list_file.read_text(encoding="utf-8").splitlines() if line.strip()] if list_file else []
    names += videos
    base = video_root or Path.cwd()
    return [Path(name) if Path(name).is_absolute() else base / name for name in names]


def run_batch(video_paths: list[Path], commit: str, mode: str, output_directory: Path, job_count: int, thread_count: int) -> None:
    """영상마다 하네스 실행 (이미 결과 JSON 이 있으면 건너뜀 = 이어 하기) > 요약 md"""
    source_directory = export_source(commit)
    executable = prepare_harness(commit, source_directory, HARNESS_ENTRY)
    output_directory.mkdir(parents=True, exist_ok=True)
    environment = {**os.environ, "MODEL_SERVER": build_model_server_command(source_directory, thread_count)}

    def analyze(video_path: Path) -> str:
        result_path = output_directory / f"{video_path.name}.json"
        if result_path.is_file():
            return f"skip {video_path.name}"
        log_path = output_directory / f"{video_path.name}.log"
        with log_path.open("w", encoding="utf-8") as log:
            completed = subprocess.run([str(executable), str(video_path), mode, str(result_path)], env=environment, stdout=log, stderr=log)
        return f"{'done' if completed.returncode == 0 else f'fail({completed.returncode})'} {video_path.name}"

    with ThreadPoolExecutor(max_workers=job_count) as pool:
        for line in pool.map(analyze, video_paths):
            print(f"[head speed] {line}", flush=True)
    summary_path = output_directory / SUMMARY_FILE_NAME
    summary_path.write_text(build_summary(output_directory, commit, mode), encoding="utf-8")
    print(f"[head speed] summary {summary_path}")


def _read_results(output_directory: Path) -> list[dict[str, Any]]:
    return [json.loads(path.read_text(encoding="utf-8")) for path in sorted(output_directory.glob("*.json"))]


def _format_events(events: list[dict[str, Any]]) -> str:
    return ", ".join(
        f"{event['seconds']:.2f}s x{event['ratio'] if event['ratio'] is not None else 'inf'}"
        f" ({event['from']}>{event['to']} {event['location']})"
        for event in events
    )


def _format_judged_events(events: list[dict[str, Any]]) -> str:
    """판정 대상 이벤트만 (발사 직후 제외), 없으면 -"""
    return _format_events([event for event in events if event["isJudged"]]) or "-"


def _count_by_location(events: list[dict[str, Any]]) -> str:
    """위치별 건수 (launch 3, seam 1 ...)"""
    counts: dict[str, int] = {}
    for event in events:
        counts[event["location"]] = counts.get(event["location"], 0) + 1
    return ", ".join(f"{location} {count}" for location, count in sorted(counts.items())) or "-"


def build_summary(output_directory: Path, commit: str, mode: str) -> str:
    """영상별 JSON > 요약 md (전체 수, 급변·재가속 건수, 화면 밖 재진입, 위반 타구 목록)"""
    results = _read_results(output_directory)
    shots = [(result, shot) for result in results for shot in result["shots"]]
    drawn = [(result, shot) for result, shot in shots if shot["headSpeed"]["frameCount"] >= 2]
    sudden = [event for _, shot in drawn for event in shot["headSpeed"]["suddenChanges"]]
    reaccelerations = [event for _, shot in drawn for event in shot["headSpeed"]["reaccelerations"]]
    # 합격 판정: Dart 판정값(isJudged, hasViolation) 그대로 (발사 직후 제외 기준은 Dart 한 곳)
    judged_sudden = [event for event in sudden if event["isJudged"]]
    judged_reaccelerations = [event for event in reaccelerations if event["isJudged"]]
    violating = [(result, shot) for result, shot in drawn if shot["headSpeed"]["hasViolation"]]
    reentries = [(result, shot) for result, shot in drawn if shot["headSpeed"]["hasOffscreenReentry"]]
    lines = [
        f"# 선 머리 화면 속도 검사 (커밋 {commit}, {mode})",
        "",
        "| 항목 | 값 |",
        "|---|---:|",
        f"| 영상 (결과 있음) | {len(results)} |",
        f"| 타구 (확정 / 후보) | {sum(1 for _, s in shots if s['tier'] == 'confirmed')} / {sum(1 for _, s in shots if s['tier'] == 'possible')} |",
        f"| 선이 움직이는 타구 (프레임 2개 이상) | {len(drawn)} |",
        f"| 외삽 꼬리 있는 타구 | {sum(1 for _, s in drawn if s['tailStartMs'] is not None)} |",
        f"| 급변 (인접 프레임 속도비 > 1.5) 전체 | {len(sudden)} ({_count_by_location(sudden)}) |",
        f"| 급변 판정 대상 (발사 직후 제외) | {len(judged_sudden)} ({_count_by_location(judged_sudden)}) |",
        f"| 감속 구간 재가속 (발사 직후 뒤 최저 대비 > 1.5) | {len(judged_reaccelerations)} ({_count_by_location(judged_reaccelerations)}) |",
        f"| 위반 타구 (판정 대상 1건 이상) | {len(violating)} |",
        f"| 화면 밖 재진입 타구 | {len(reentries)} |",
        "",
        "## 위반 타구",
        "",
        "| 영상 | 구분 | 임팩트 | 꼬리 | 급변 | 재가속 |",
        "|---|---|---:|---|---|---|",
    ]
    for result, shot in violating[:MAX_LISTED_SHOTS]:
        tail = "-" if shot["tailStartMs"] is None else f"{shot['tailStartMs'] / 1000:.2f}s~"
        lines.append(
            f"| {result['video']} | {shot['tier']} | {shot['impactMs'] / 1000:.2f}s | {tail} | "
            f"{_format_judged_events(shot['headSpeed']['suddenChanges'])} | {_format_judged_events(shot['headSpeed']['reaccelerations'])} |"
        )
    if len(violating) > MAX_LISTED_SHOTS:
        lines.append(f"\n(나머지 {len(violating) - MAX_LISTED_SHOTS}건은 영상별 JSON)")
    failed = sorted(path.name.removesuffix(".log") for path in output_directory.glob("*.log") if not (output_directory / f"{path.name.removesuffix('.log')}.json").is_file())
    if failed:
        lines += ["", f"실행 실패 {len(failed)}편: {', '.join(failed)}"]
    return "\n".join(lines) + "\n"
