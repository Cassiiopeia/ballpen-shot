"""NAS 세션 명령: 목록(재전송 판 표시), 받기(최신 기본, 이전 판 선택), 진행 이벤트 따라 읽기, 이슈 대체 생성(에이전트 PAT)"""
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
# 이슈 제목·본문, 재전송 판 폴더 규칙은 서버 코드와 같은 원본 사용
sys.path.insert(0, str(REPOSITORY_ROOT / "server" / "field_feedback"))
from app.bundle_versions import VERSION_FOLDER_PATTERN, VERSIONED_FILE_NAMES, VERSIONS_DIRECTORY_NAME  # noqa: E402
from app.issue_reporter import build_issue_for_session_directory  # noqa: E402

SESSION_ID_PATTERN = re.compile(r"^[0-9a-f]{16}$")
SMALL_SESSION_FILES = ("session.json", "events.ndjson", "debug.json", "note.json", "issue.json")
DEFAULT_FETCH_ROOT = Path("/tmp/ballpen_field_feedback")
GITHUB_OWNER, GITHUB_REPOSITORY = "Cassiiopeia", "ballpen-shot"
ISSUE_LABEL = "현장 피드백"
PROJECTOPS_CLI = Path.home() / ".projectops" / "bin" / "projectops_cli.py"

# NAS 쪽 목록 스크립트: 세션마다 경로·묶음 도착·이슈·이벤트 수·마지막 이벤트·영상 크기·재전송 판 > JSON 한 줄
# 인자: 데이터 루트, 일수, 이전 판 폴더 이름(versions), 이전 판 폴더 이름 형식 (서버 app/bundle_versions.py 와 같은 값을 넘김)
_REMOTE_LIST_SCRIPT = r"""
import json, os, re, sys, datetime
root, days, versions_name, version_pattern = sys.argv[1], int(sys.argv[2]), sys.argv[3], re.compile(sys.argv[4])
cutoff = (datetime.date.today() - datetime.timedelta(days=days)).strftime('%Y%m%d')
def memo_of(note_path):
    try:
        return str(json.load(open(note_path)).get('memo') or '')[:40]
    except Exception:
        return ''
def received_label(received_at):
    try:
        return datetime.datetime.fromisoformat(received_at).strftime('%Y%m%d-%H%M%S')
    except Exception:
        return None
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
        versions_path = os.path.join(path, versions_name)
        previous = []
        for folder in os.listdir(versions_path) if os.path.isdir(versions_path) else []:
            matched = version_pattern.match(folder)
            if matched:
                previous.append({'version': int(matched.group(1)), 'receivedAt': matched.group(2),
                                 'memo': memo_of(os.path.join(versions_path, folder, 'note.json'))})
        previous.sort(key=lambda version: version['version'])
        has_bundle = bool(session.get('bundleReceivedAt'))
        rows.append({'path': day + '/' + name, 'sessionId': name[-16:], 'mode': session.get('mode'),
                     'kind': session.get('kind') or 'manual',
                     'bundle': has_bundle, 'issue': issue.get('issueUrl'),
                     'events': len(lines), 'lastEvent': last_type,
                     'videoMb': round(os.path.getsize(video) / 1048576, 1) if os.path.exists(video) else None,
                     'latestVersion': (previous[-1]['version'] if previous else 0) + 1 if has_bundle else None,
                     'latestReceivedAt': received_label(session.get('bundleReceivedAt')),
                     'latestMemo': memo_of(os.path.join(path, 'note.json')),
                     'previousVersions': previous})
print(json.dumps(rows))
"""


def list_sessions(credential: SshCredential, days: int) -> list[dict]:
    output = run_remote(
        credential,
        f"python3 -c {shlex.quote(_REMOTE_LIST_SCRIPT)} {shlex.quote(NAS_DATA_ROOT)} {days} "
        f"{shlex.quote(VERSIONS_DIRECTORY_NAME)} {shlex.quote(VERSION_FOLDER_PATTERN.pattern)}",
    )
    return json.loads(output or "[]")


# 세션 종류 > 목록 표시 이름 (자동 전송 묶음 구분, 종류 없는 옛 세션은 manual)
KIND_LABEL_BY_KIND = {"manual": "의견", "auto_crash": "자동:종료", "auto_failure": "자동:실패"}


def to_kind_label(kind: str | None) -> str:
    return KIND_LABEL_BY_KIND.get(kind or "manual", str(kind))


def print_session_table(sessions: list[dict]) -> None:
    print(f"{'경로':<48} {'종류':<9} {'방식':<8} {'묶음':<4} {'판':>3} {'이벤트':>6} {'마지막':<10} {'영상MB':>7}  이슈")
    for row in sessions:
        latest_version = f"v{row['latestVersion']}" if row.get("latestVersion") else "-"
        print(
            f"{row['path']:<48} {to_kind_label(row.get('kind')):<9} {str(row['mode']):<8} {'O' if row['bundle'] else '-':<4} "
            f"{latest_version:>3} {row['events']:>6} "
            f"{str(row['lastEvent']):<10} {'-' if row['videoMb'] is None else row['videoMb']:>7}  {row['issue'] or '-'}"
        )
        for line in format_version_lines(row):
            print(line)


def format_version_lines(row: dict) -> list[str]:
    """재전송된 세션만: 판마다 한 줄 (번호, 받은 시각, 메모 앞부분), 마지막이 최신"""
    if not row.get("previousVersions"):
        return []
    lines = [f"    v{version['version']}  {version['receivedAt']}  {version['memo']}" for version in row["previousVersions"]]
    lines.append(f"    v{row['latestVersion']}  {row.get('latestReceivedAt') or '-'}  {row.get('latestMemo', '')}  (최신)")
    return lines


def resolve_session_path(credential: SshCredential, session_id: str) -> str:
    """세션 id > NAS 상대 경로 (YYYYMMDD/HHmmss_기기_id)"""
    if not SESSION_ID_PATTERN.fullmatch(session_id):
        raise SystemExit("session id must be 16 lowercase hex")
    output = run_remote(credential, f"cd {shlex.quote(NAS_DATA_ROOT)} && ls -d */*_{session_id} 2>/dev/null || true").split()
    if not output:
        raise SystemExit(f"session not found: {session_id}")
    return output[0]


def parse_archived_version_folders(folder_names: list[str]) -> dict[int, str]:
    """versions/ 안 폴더 이름 목록 > {판 번호: 폴더 이름} (이름 형식 밖은 무시)"""
    archived: dict[int, str] = {}
    for folder_name in folder_names:
        matched = VERSION_FOLDER_PATTERN.fullmatch(folder_name)
        if matched:
            archived[int(matched.group(1))] = folder_name
    return archived


def select_archived_versions_to_fetch(
    archived_folders: dict[int, str], requested_version: int | None, is_every_version_included: bool
) -> list[int]:
    """받을 이전 판 번호: 전부 / 지정한 1개 / 없음 (최신 판은 세션 루트라 항상 받음, 없는 판 번호는 종료)"""
    latest_version = max(archived_folders, default=0) + 1
    if is_every_version_included:
        return sorted(archived_folders)
    if requested_version is None or requested_version == latest_version:
        return []
    if requested_version not in archived_folders:
        raise SystemExit(f"version not found: v{requested_version} (available: v1..v{latest_version})")
    return [requested_version]


def fetch_session(
    credential: SshCredential,
    session_id: str,
    destination_root: Path,
    is_video_included: bool,
    requested_version: int | None = None,
    is_every_version_included: bool = False,
) -> Path:
    """세션 파일 받기 > 로컬 폴더 (있는 파일만): 루트 = 최신 판, 이전 판은 지정했을 때만 versions/<폴더>/ 로"""
    relative_path = resolve_session_path(credential, session_id)
    remote_directory = f"{NAS_DATA_ROOT}/{relative_path}"
    existing = run_remote(credential, f"ls {shlex.quote(remote_directory)}").split()
    archived_folders = _list_archived_version_folders(credential, remote_directory, existing)
    versions_to_fetch = select_archived_versions_to_fetch(archived_folders, requested_version, is_every_version_included)
    wanted = [name for name in (*SMALL_SESSION_FILES, "video.mp4") if name in existing and (is_video_included or name != "video.mp4")]
    local_directory = destination_root / relative_path.replace("/", "_")
    copy_from_nas(credential, [f"{remote_directory}/{name}" for name in wanted], local_directory)
    for version_number in versions_to_fetch:
        _fetch_archived_version(credential, remote_directory, archived_folders[version_number], local_directory)
    (local_directory / ".nas_path").write_text(relative_path, encoding="utf-8")
    _print_version_summary(archived_folders, versions_to_fetch)
    return local_directory


def _list_archived_version_folders(credential: SshCredential, remote_directory: str, existing_names: list[str]) -> dict[int, str]:
    if VERSIONS_DIRECTORY_NAME not in existing_names:
        return {}
    versions_directory = shlex.quote(f"{remote_directory}/{VERSIONS_DIRECTORY_NAME}")
    return parse_archived_version_folders(run_remote(credential, f"ls {versions_directory}").split())


def _fetch_archived_version(credential: SshCredential, remote_directory: str, folder_name: str, local_directory: Path) -> None:
    remote_version_directory = f"{remote_directory}/{VERSIONS_DIRECTORY_NAME}/{folder_name}"
    existing = run_remote(credential, f"ls {shlex.quote(remote_version_directory)}").split()
    copy_from_nas(
        credential,
        [f"{remote_version_directory}/{name}" for name in VERSIONED_FILE_NAMES if name in existing],
        local_directory / VERSIONS_DIRECTORY_NAME / folder_name,
    )


def _print_version_summary(archived_folders: dict[int, str], fetched_versions: list[int]) -> None:
    """재전송된 세션이면 판 구성을 알림 (표준 오류, 표준 출력은 받은 경로만 유지)"""
    if not archived_folders:
        return
    latest_version = max(archived_folders) + 1
    previous = ", ".join(f"v{number}{'*' if number in fetched_versions else ''}" for number in sorted(archived_folders))
    print(
        f"versions: latest v{latest_version} (session root), previous {previous} (* fetched; use --version N or --all-versions)",
        file=sys.stderr,
    )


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
