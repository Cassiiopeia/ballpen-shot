#!/usr/bin/env python3
"""볼펜샷 현장 피드백 에이전트 도구
명령: list, fetch, tail, create-issues, reanalyze, compare, head-speed, deploy-server, rotate-token
NAS 접속은 projectops 저장 자격(기본 synology-chan4760), 주소·비밀번호는 출력하지 않음"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from head_speed_batch import build_summary, read_video_paths, resolve_commit, run_batch  # noqa: E402
from nas_access import load_ssh_credential  # noqa: E402
from reanalysis import build_comparison_table, reanalyze_session  # noqa: E402
from server_deploy import deploy_server, rotate_app_token  # noqa: E402
from session_commands import (  # noqa: E402
    DEFAULT_FETCH_ROOT,
    create_missing_issues,
    fetch_session,
    list_sessions,
    print_session_table,
    tail_events,
)

DEFAULT_LIST_DAYS = 7


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="ballpen-shot field feedback tool")
    commands = parser.add_subparsers(dest="command", required=True)

    list_command = commands.add_parser("list", help="NAS 세션 목록 (재전송된 세션은 판별 한 줄씩 함께 표시)")
    list_command.add_argument("--days", type=int, default=DEFAULT_LIST_DAYS)
    list_command.add_argument("--json", action="store_true", help="JSON 출력")

    fetch_command = commands.add_parser("fetch", help="세션 파일 받기 (기본: 최신 판, 재전송된 세션의 이전 판은 선택)")
    fetch_command.add_argument("session_id")
    fetch_command.add_argument("--dest", type=Path, default=DEFAULT_FETCH_ROOT)
    fetch_command.add_argument("--without-video", action="store_true")
    version_selection = fetch_command.add_mutually_exclusive_group()
    version_selection.add_argument("--version", type=int, help="이전 판 번호 1개도 받기 (versions/ 아래, list 의 v1, v2 ...)")
    version_selection.add_argument("--all-versions", action="store_true", help="이전 판 전부 받기")

    tail_command = commands.add_parser("tail", help="진행 이벤트 보기")
    tail_command.add_argument("session_id")
    tail_command.add_argument("--follow", action="store_true", help="새 이벤트 계속 따라 읽기 (Ctrl-C 종료)")

    issue_command = commands.add_parser("create-issues", help="묶음 도착·이슈 없음 세션 > 이슈 생성 (서버 이슈 생성이 꺼졌을 때)")
    issue_command.add_argument("--days", type=int, default=DEFAULT_LIST_DAYS)
    issue_command.add_argument("--apply", action="store_true", help="없으면 미리보기만")

    reanalyze_command = commands.add_parser("reanalyze", help="받은 세션 영상을 PC AOT 하네스로 같은 방식 재분석 > 비교표")
    reanalyze_command.add_argument("session_directory", type=Path)
    reanalyze_command.add_argument("--commit", help="session.json 의 app.commit 대신 쓸 커밋")
    reanalyze_command.add_argument("--threads", type=int, default=1, help="ORT 스레드 수")

    compare_command = commands.add_parser("compare", help="debug.json <-> pc_result.json 비교표만")
    compare_command.add_argument("session_directory", type=Path)

    head_speed_command = commands.add_parser("head-speed", help="영상 목록 선 머리 화면 속도 검사 (#133) > 영상별 JSON + summary.md")
    head_speed_command.add_argument("videos", nargs="*", help="영상 경로 (목록 파일과 함께 써도 됨)")
    head_speed_command.add_argument("--list", type=Path, help="영상 목록 파일 (한 줄 한 영상)")
    head_speed_command.add_argument("--video-root", type=Path, help="목록의 상대 경로 기준 폴더")
    head_speed_command.add_argument("--commit", help="분석 코드 커밋 (기본 HEAD)")
    head_speed_command.add_argument("--mode", default="fast", choices=("quickest", "fast", "best"))
    head_speed_command.add_argument("--output", type=Path, required=True, help="결과 폴더 (레포 밖, 같은 폴더면 이어 하기)")
    head_speed_command.add_argument("--jobs", type=int, default=3, help="동시 영상 수")
    head_speed_command.add_argument("--threads", type=int, default=4, help="영상당 ORT 스레드 수")
    head_speed_command.add_argument("--summary-only", action="store_true", help="실행 없이 결과 폴더 요약만 다시 씀")

    commands.add_parser("deploy-server", help="server/field_feedback 을 NAS 에 배포 (compose 빌드·기동)")
    token_command = commands.add_parser("rotate-token", help="앱 토큰 새로 발급 (~/.projectops/field_feedback_token)")
    token_command.add_argument("--keep-previous", action="store_true", help="이전 토큰도 유지 (교체 기간)")
    return parser


def _print_comparison(session_directory: Path) -> None:
    app_debug = json.loads((session_directory / "debug.json").read_text(encoding="utf-8"))
    pc_result = json.loads((session_directory / "pc_result.json").read_text(encoding="utf-8"))
    print(build_comparison_table(app_debug, pc_result))


def _run_head_speed(arguments: argparse.Namespace) -> None:
    commit = resolve_commit(arguments.commit)
    if arguments.summary_only:
        print(build_summary(arguments.output, commit, arguments.mode))
        return
    video_paths = read_video_paths(arguments.list, arguments.video_root, arguments.videos)
    run_batch(video_paths, commit, arguments.mode, arguments.output, arguments.jobs, arguments.threads)


def main() -> None:
    arguments = _build_parser().parse_args()
    if arguments.command in ("reanalyze", "compare"):
        if arguments.command == "reanalyze":
            print(f"pc result: {reanalyze_session(arguments.session_directory, arguments.commit, arguments.threads)}")
        _print_comparison(arguments.session_directory)
        return
    if arguments.command == "head-speed":
        _run_head_speed(arguments)
        return
    credential = load_ssh_credential()
    if arguments.command == "list":
        sessions = list_sessions(credential, arguments.days)
        print(json.dumps(sessions, ensure_ascii=False, indent=1)) if arguments.json else print_session_table(sessions)
    elif arguments.command == "fetch":
        print(fetch_session(
            credential, arguments.session_id, arguments.dest, not arguments.without_video, arguments.version, arguments.all_versions
        ))
    elif arguments.command == "tail":
        tail_events(credential, arguments.session_id, arguments.follow)
    elif arguments.command == "create-issues":
        create_missing_issues(credential, arguments.days, arguments.apply)
    elif arguments.command == "deploy-server":
        print(deploy_server(credential))
    elif arguments.command == "rotate-token":
        rotate_app_token(credential, arguments.keep_previous)
        print("token rotated: ~/.projectops/field_feedback_token (value not printed)")


if __name__ == "__main__":
    main()
