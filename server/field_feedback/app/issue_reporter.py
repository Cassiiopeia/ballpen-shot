"""묶음 도착 > 이슈 보고: 이미 있음(issue.json) > 꺼짐 > 생성 > 실패 순 판단
세션 폴더 파일 읽기 > 제목·본문은 서버·에이전트 도구 공통 (build_issue_for_session_directory)"""
from __future__ import annotations

import json
import logging
from datetime import datetime
from pathlib import Path
from typing import Any

from app.github_issue_client import GithubIssueClient, IssueCreationError
from app.issue_body import build_issue_body, build_issue_title
from app.session_storage import (
    DEBUG_FILE_NAME,
    EVENTS_FILE_NAME,
    NOTE_FILE_NAME,
    SESSION_FILE_NAME,
    SessionStorage,
)

logger = logging.getLogger("field_feedback.issue")

# issue_status 값: created 새로 만듦, exists 이미 있음, disabled 서버 이슈 생성 꺼짐, failed 생성 실패
ISSUE_STATUS_CREATED = "created"
ISSUE_STATUS_EXISTS = "exists"
ISSUE_STATUS_DISABLED = "disabled"
ISSUE_STATUS_FAILED = "failed"
ISSUE_CREATED_BY_SERVER = "server"


def _read_json_or_empty(path: Path) -> dict[str, Any]:
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, UnicodeDecodeError, json.JSONDecodeError):
        return {}
    return parsed if isinstance(parsed, dict) else {}


def read_event_lines(events_path: Path) -> list[dict[str, Any]]:
    """events.ndjson > 객체 목록 (깨진 줄 무시)"""
    if not events_path.is_file():
        return []
    events: list[dict[str, Any]] = []
    for line in events_path.read_text(encoding="utf-8", errors="replace").splitlines():
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        if isinstance(event, dict):
            events.append(event)
    return events


def build_issue_for_session_directory(session_directory: Path, relative_session_path: str) -> tuple[str, str]:
    """세션 폴더 > (이슈 제목, 본문)"""
    session = _read_json_or_empty(session_directory / SESSION_FILE_NAME)
    note = _read_json_or_empty(session_directory / NOTE_FILE_NAME)
    debug = _read_json_or_empty(session_directory / DEBUG_FILE_NAME)
    events = read_event_lines(session_directory / EVENTS_FILE_NAME)
    title = build_issue_title(session, note)
    body = build_issue_body(session, note, debug, events, relative_session_path)
    return title, body


def report_bundle_issue(
    storage: SessionStorage,
    session_directory: Path,
    issue_client: GithubIssueClient,
    now: datetime,
) -> tuple[str | None, str]:
    """묶음 1건 이슈 처리 > (이슈 주소 또는 None, issue_status)"""
    existing_marker = storage.read_issue_marker(session_directory)
    if existing_marker and existing_marker.get("issueUrl"):
        return existing_marker["issueUrl"], ISSUE_STATUS_EXISTS
    if not issue_client.is_enabled():
        return None, ISSUE_STATUS_DISABLED
    relative_path = storage.relative_session_path(session_directory)
    title, body = build_issue_for_session_directory(session_directory, relative_path)
    try:
        issue_url = issue_client.create_issue(title, body)
    except IssueCreationError as error:
        logger.warning("[issue] failed : session %s : %s", session_directory.name[-16:], error)
        return None, ISSUE_STATUS_FAILED
    storage.write_issue_marker(session_directory, issue_url, ISSUE_CREATED_BY_SERVER, now)
    logger.info("[issue] created : session %s", session_directory.name[-16:])
    return issue_url, ISSUE_STATUS_CREATED
