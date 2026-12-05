"""NAS 세션 명령: 목록, 받기, 진행 이벤트 따라 읽기, 이슈 대체 생성(에이전트 PAT)"""
from __future__ import annotations

import json
import re
import shlex
import subprocess
import sys
import tempfile
from datetime import datetime
from pathlib import Path

from nas_access import NAS_DATA_ROOT, SshCredential, copy_from_nas, run_remote, stream_remote

REPOSITORY_ROOT = Path(__file__).resolve().parents[2]
# 이슈 제목·본문은 서버 코드와 같은 원본 사용
sys.path.insert(0, str(REPOSITORY_ROOT / "server" / "field_feedback"))
from app.issue_reporter import build_issue_for_session_directory  # noqa: E402

SESSION_ID_PATTERN = re.compile(r"^[0-9a-f]{16}$")
SMALL_SESSION_FILES = ("session.json", "events.ndjson", "debug.json", "note.json", "issue.json")
DEFAULT_FETCH_ROOT = Path("/tmp/ballpen_field_feedback")
GITHUB_OWNER, GITHUB_REPOSITORY = "Cassiiopeia", "ballpen-shot"
ISSUE_LABEL = "현장 피드백"
PROJECTOPS_CLI = Path.home() / ".projectops" / "bin" / "projectops_cli.py"

# NAS 쪽 목록 스크립트: 세션마다 경로·묶음 도착·이슈·이벤트 수·마지막 이벤트·영상 크기 > JSON 한 줄
_REMOTE_LIST_SCRIPT = r"""
import json, os, sys, datetime
root, days = sys.argv[1], int(sys.argv[2])
cutoff = (datetime.date.today() - datetime.timedelta(days=days)).strftime('%Y%m%d')
rows = []
for day in sorted(os.listdir(root)) if os.path.isdir(root) else []:
    if not (day.isdigit() and len(day) == 8 and day >= cutoff):
        continue
    for name in sorted(os.listdir(os.path.join(root, day))):
        path = os.path.join(root, day, name)
        def load(file):
            try:
                return json.load(open(os.path.join(path, file)))
            except Exception:
                return {}
        session, issue = load('session.json'), load('issue.json')
        events_path = os.path.join(path, 'events.ndjson')
        lines = open(events_path, errors='replace').read().splitlines() if os.path.exists(events_path) else []
        try:
            last_type = json.loads(lines[-1]).get('type') if lines else None
        except Exception:
            last_type = '?'
        video = os.path.join(path, 'video.mp4')
        rows.append({'path': day + '/' + name, 'sessionId': name[-16:], 'mode': session.get('mode'),
                     'bundle': bool(session.get('bundleReceivedAt')), 'issue': issue.get('issueUrl'),
                     'events': len(lines), 'lastEvent': last_type,
                     'videoMb': round(os.path.getsize(video) / 1048576, 1) if os.path.exists(video) else None})
print(json.dumps(rows))
"""


def list_sessions(credential: SshCredential, days: int) -> list[dict]:
    output = run_remote(credential, f"python3 -c {shlex.quote(_REMOTE_LIST_SCRIPT)} {shlex.quote(NAS_DATA_ROOT)} {days}")
    return json.loads(output or "[]")


def print_session_table(sessions: list[dict]) -> None:
    print(f"{'경로':<48} {'방식':<8} {'묶음':<4} {'이벤트':>6} {'마지막':<10} {'영상MB':>7}  이슈")
    for row in sessions:
        print(
            f"{row['path']:<48} {str(row['mode']):<8} {'O' if row['bundle'] else '-':<4} {row['events']:>6} "
            f"{str(row['lastEvent']):<10} {'-' if row['videoMb'] is None else row['videoMb']:>7}  {row['issue'] or '-'}"
        )


def resolve_session_path(credential: SshCredential, session_id: str) -> str:
    """세션 id > NAS 상대 경로 (YYYYMMDD/HHmmss_기기_id)"""
    if not SESSION_ID_PATTERN.fullmatch(session_id):
        raise SystemExit("session id must be 16 lowercase hex")
    output = run_remote(credential, f"cd {shlex.quote(NAS_DATA_ROOT)} && ls -d */*_{session_id} 2>/dev/null || true").split()
    if not output:
        raise SystemExit(f"session not found: {session_id}")
    return output[0]


def fetch_session(credential: SshCredential, session_id: str, destination_root: Path, is_video_included: bool) -> Path:
    """세션 파일 받기 > 로컬 폴더 (있는 파일만)"""
    relative_path = resolve_session_path(credential, session_id)
    remote_directory = f"{NAS_DATA_ROOT}/{relative_path}"
    existing = run_remote(credential, f"ls {shlex.quote(remote_directory)}").split()
    wanted = [name for name in (*SMALL_SESSION_FILES, "video.mp4") if name in existing and (is_video_included or name != "video.mp4")]
    local_directory = destination_root / relative_path.replace("/", "_")
    copy_from_nas(credential, [f"{remote_directory}/{name}" for name in wanted], local_directory)
    (local_directory / ".nas_path").write_text(relative_path, encoding="utf-8")
    return local_directory


def _describe_event(event: dict) -> str:
    keys = ("t", "type", "stage", "progress", "etaMs", "unit")
    return " ".join(f"{key}={event[key]}" for key in keys if key in event) or json.dumps(event, ensure_ascii=False)[:160]


def tail_events(credential: SshCredential, session_id: str, is_following: bool) -> None:
    """진행 이벤트 따라 읽기 (--follow 면 Ctrl-C 까지)"""
    remote_file = f"{NAS_DATA_ROOT}/{resolve_session_path(credential, session_id)}/events.ndjson"
    command = f"tail -n +1 {'-F' if is_following else ''} {shlex.quote(remote_file)}"
    process = stream_remote(credential, command)
    try:
        for line in process.stdout:
            try:
                print(_describe_event(json.loads(line)), flush=True)
            except json.JSONDecodeError:
                print(line.rstrip(), flush=True)
    except KeyboardInterrupt:
        pass
    finally:
        process.terminate()


def create_missing_issues(credential: SshCredential, days: int, is_applied: bool) -> None:
    """묶음 도착·이슈 없음 세션 > 이슈 생성(에이전트 PAT, projectops CLI) > NAS issue.json 표시 (중복 방지)"""
    pending = [row for row in list_sessions(credential, days) if row["bundle"] and not row["issue"]]
    if not pending:
        print("no session waiting for an issue")
        return
    for row in pending:
        with tempfile.TemporaryDirectory() as temporary_directory:
            local_directory = fetch_session(credential, row["sessionId"], Path(temporary_directory), is_video_included=False)
            title, body = build_issue_for_session_directory(local_directory, row["path"])
            if not is_applied:
                print(f"[dry-run] {row['path']} > {title}")
                continue
            issue_url = _create_issue_with_projectops(Path(temporary_directory), title, body)
            marker = json.dumps({"issueUrl": issue_url, "createdBy": "agent-tool", "createdAt": datetime.now().astimezone().isoformat()})
            marker_path = shlex.quote(f"{NAS_DATA_ROOT}/{row['path']}/issue.json")
            run_remote(credential, f"printf '%s\\n' {shlex.quote(marker)} > {marker_path}")
            print(f"created {issue_url} for {row['path']}")


def _create_issue_with_projectops(work_directory: Path, title: str, body: str) -> str:
    request_path, response_path = work_directory / "issue_request.json", work_directory / "issue_response.json"
    request_path.write_text(json.dumps({"title": title, "body": body, "labels": [ISSUE_LABEL]}, ensure_ascii=False), encoding="utf-8")
    completed = subprocess.run(
        ["python3", str(PROJECTOPS_CLI), "github", "api", "POST", GITHUB_OWNER, GITHUB_REPOSITORY, "issues",
         "--body-file", str(request_path), "--out", str(response_path), "--write"],
        capture_output=True, text=True, env={"PYTHONIOENCODING": "utf-8", "PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin",
                                              "HOME": str(Path.home())}, check=False,
    )
    try:
        return json.loads(response_path.read_text(encoding="utf-8"))["html_url"]
    except (FileNotFoundError, KeyError, json.JSONDecodeError):
        raise SystemExit(f"issue creation failed: {completed.stdout[-300:]}") from None
