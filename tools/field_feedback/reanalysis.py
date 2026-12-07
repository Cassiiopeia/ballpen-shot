"""받은 세션 재분석·비교: 세션 커밋 소스(git archive) > AOT 하네스 빌드(커밋별 캐시) > 같은 방식 재분석 > 앱 debug.json 과 비교표
하네스: aot_harness/ (dart:ui·flutter/foundation·services 만 shim 으로 바꾸고 계산 코드는 그대로, M6 v2 측정 하네스와 같은 방식)"""
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

REPOSITORY_ROOT = Path(__file__).resolve().parents[2]
# 키 읽기·단계 시간은 서버 이슈 본문과 같은 원본 사용
sys.path.insert(0, str(REPOSITORY_ROOT / "server" / "field_feedback"))
from app.issue_body import pick_value, read_stage_milliseconds  # noqa: E402
HARNESS_TEMPLATE = Path(__file__).resolve().parent / "aot_harness"
CACHE_ROOT = Path(os.environ.get("FIELD_FEEDBACK_CACHE", "/tmp/ballpen_field_feedback/cache"))
# 모델 서버 파이썬 (onnxruntime·numpy 필요), 기본은 roi_prototype 가상환경
MODEL_PYTHON = os.environ.get(
    "FIELD_FEEDBACK_MODEL_PYTHON",
    str(Path.home() / "Desktop/Programming/project/ballpen-shot-fixtures/roi_prototype/.venv/bin/python"),
)
HARNESS_TEST_SOURCES = ("test/features/auto_track/ffmpeg_swing_source.dart", "test/features/auto_track/python_ball_model_runtime.dart")
# 평가 도구 소스: 커밋이 아니라 현재 작업 트리에서 복사 (옛 커밋에도 같은 검사 적용, 진입점이 쓸 때만 컴파일됨)
HARNESS_TOOL_SOURCES = ("tool/eval/trajectory_head_speed_check.dart", "tool/eval/trajectory_head_speed_report.dart")
# 앱 import > 하네스 shim import
IMPORT_REPLACEMENTS = (
    ("import 'dart:ui';", "import 'package:ballpen_shot/aot_ui.dart';"),
    ("import 'package:flutter/foundation.dart';", "import 'package:ballpen_shot/aot_foundation.dart';"),
    ("import 'package:flutter/services.dart';", "import 'package:ballpen_shot/aot_services.dart';"),
)
# 같은 타구로 볼 임팩트 시각 차 (ms, 60fps 2프레임)
IMPACT_MATCH_TOLERANCE_MS = 34.0
COMMIT_PATTERN = re.compile(r"^[0-9a-f]{7,40}$")


def _run(command: list[str], **options) -> None:
    subprocess.run(command, check=True, **options)


def export_source(commit: str) -> Path:
    """세션 커밋 > lib·하네스 시험 소스·모델 (git archive, 작업 트리·worktree 안 건드림)"""
    source_directory = CACHE_ROOT / f"source_{commit}"
    if (source_directory / "lib").is_dir():
        return source_directory
    source_directory.mkdir(parents=True, exist_ok=True)
    archive = subprocess.run(
        ["git", "-C", str(REPOSITORY_ROOT), "archive", "--format=tar", commit, "lib", "assets/models", *HARNESS_TEST_SOURCES],
        capture_output=True, check=True,
    )
    _run(["tar", "-x", "-C", str(source_directory)], input=archive.stdout)
    return source_directory


def prepare_harness(commit: str, source_directory: Path, entry: str = "reanalyze") -> Path:
    """하네스 사본 > lib 동기화(import 치환) > dart compile exe bin/<entry>.dart (커밋·진입점별 1회)"""
    harness_directory = CACHE_ROOT / f"harness_{commit}_{entry}"
    executable = harness_directory / entry
    if executable.is_file():
        return executable
    shutil.rmtree(harness_directory, ignore_errors=True)
    shutil.copytree(HARNESS_TEMPLATE, harness_directory)
    library_directory = harness_directory / "lib"
    shutil.copytree(source_directory / "lib", library_directory)
    (library_directory / "harness").mkdir()
    for relative_path in HARNESS_TEST_SOURCES:
        shutil.copy(source_directory / relative_path, library_directory / "harness" / Path(relative_path).name)
    for relative_path in HARNESS_TOOL_SOURCES:
        shutil.copy(REPOSITORY_ROOT / relative_path, library_directory / "harness" / Path(relative_path).name)
    for shim_file in (harness_directory / "shim").glob("*.dart"):
        shutil.copy(shim_file, library_directory / shim_file.name)
    for dart_file in library_directory.rglob("*.dart"):
        text = dart_file.read_text(encoding="utf-8")
        replaced = text
        for original, substitute in IMPORT_REPLACEMENTS:
            replaced = replaced.replace(original, substitute)
        if replaced != text:
            dart_file.write_text(replaced, encoding="utf-8")
    _run(["dart", "pub", "get", "--offline"], cwd=harness_directory, stdout=subprocess.DEVNULL)
    _run(["dart", "compile", "exe", f"bin/{entry}.dart", "-o", str(executable)], cwd=harness_directory, stdout=subprocess.DEVNULL)
    return executable


def reanalyze_session(session_directory: Path, commit_override: str | None, thread_count: int) -> Path:
    """받은 세션 폴더 > pc_result.json (세션의 커밋·분석 방식 그대로)"""
    session = json.loads((session_directory / "session.json").read_text(encoding="utf-8"))
    commit = commit_override or str((session.get("app") or {}).get("commit") or "")
    if not COMMIT_PATTERN.fullmatch(commit):
        raise SystemExit("session has no app.commit; pass --commit")
    mode = str(session.get("mode") or "best")
    video_path = session_directory / "video.mp4"
    if not video_path.is_file():
        raise SystemExit("video.mp4 missing; fetch without --without-video")
    source_directory = export_source(commit)
    executable = prepare_harness(commit, source_directory)
    output_path = session_directory / "pc_result.json"
    model_server = build_model_server_command(source_directory, thread_count)
    _run([str(executable), str(video_path), mode, str(output_path)], env={**os.environ, "MODEL_SERVER": model_server})
    return output_path


def build_model_server_command(source_directory: Path, thread_count: int) -> str:
    """모델 서버 명령 (하네스 MODEL_SERVER 환경변수 값, 커밋의 assets/models)"""
    return f"{MODEL_PYTHON} -I -B {HARNESS_TEMPLATE / 'ort_server.py'} {source_directory / 'assets/models'} {thread_count}"


def _impact_milliseconds(shot: dict[str, Any]) -> float | None:
    """타구 > 임팩트 ms (앱 debug.json 키 이름 여러 형태 허용)"""
    value = pick_value(shot, "impactMs", "impact_ms", "impactTimeMs", "timeMs")
    if value is None and pick_value(shot, "impactMicros", "impact_micros") is not None:
        value = float(pick_value(shot, "impactMicros", "impact_micros")) / 1000
    return float(value) if isinstance(value, (int, float)) else None


def _shots(report: dict[str, Any], camel: str, snake: str) -> list[float]:
    container = report.get("result") if isinstance(report.get("result"), dict) else report
    shots = pick_value(container, camel, snake) or []
    return sorted(time for time in (_impact_milliseconds(shot) for shot in shots if isinstance(shot, dict)) if time is not None)


def build_comparison_table(app_debug: dict[str, Any], pc_result: dict[str, Any]) -> str:
    """앱 debug.json <-> PC 재분석 > 마크다운 표 (단계 시간, 타구 임팩트 시각 일치)"""
    lines = ["| 단계 | 앱 ms | PC ms |", "|---|---:|---:|"]
    app_stages, pc_stages = read_stage_milliseconds(app_debug, []), read_stage_milliseconds(pc_result, [])
    for stage in dict.fromkeys([*app_stages, *pc_stages]):
        lines.append(f"| {stage} | {app_stages.get(stage, '-')} | {pc_stages.get(stage, '-')} |")
    lines.append(f"| 전체 | {pick_value(app_debug, 'totalMs', 'total_ms') or '-'} | {pc_result.get('totalMs', '-')} |")
    lines += ["", "| 구분 | 앱 임팩트 ms | PC 임팩트 ms | 일치 |", "|---|---|---|---|"]
    for label, camel, snake in (("확정", "confirmedShots", "confirmed_shots"), ("후보", "possibleShots", "possible_shots")):
        app_times, pc_times = _shots(app_debug, camel, snake), _shots(pc_result, camel, snake)
        matched = sum(1 for time in app_times if any(abs(time - other) <= IMPACT_MATCH_TOLERANCE_MS for other in pc_times))
        verdict = "같음" if matched == len(app_times) == len(pc_times) else f"{matched}/{max(len(app_times), len(pc_times))}"
        lines.append(f"| {label} | {', '.join(f'{time:.0f}' for time in app_times) or '-'} | {', '.join(f'{time:.0f}' for time in pc_times) or '-'} | {verdict} |")
    return "\n".join(lines)
