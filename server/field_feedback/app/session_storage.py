"""세션 폴더 저장소: 생성, id로 찾기, 이벤트 이어 쓰기, 묶음 완료·이슈 기록
구조: {root}/YYYYMMDD/HHmmss_<기기>_<세션id>/{session.json, events.ndjson, video.mp4, debug.json, note.json, issue.json}"""
from __future__ import annotations

import json
import re
import secrets
import threading
from datetime import datetime
from pathlib import Path
from typing import Any

# 세션 id: 16자 소문자 hex (서버 발급만 허용 > 경로 이동 차단)
SESSION_ID_PATTERN = re.compile(r"^[0-9a-f]{16}$")
DAY_FOLDER_PATTERN = re.compile(r"^\d{8}$")
# 기기 이름 조각: 영숫자·하이픈만, 32자
DEVICE_LABEL_MAX_LENGTH = 32
DEVICE_LABEL_DISALLOWED = re.compile(r"[^A-Za-z0-9-]+")

SESSION_FILE_NAME = "session.json"
EVENTS_FILE_NAME = "events.ndjson"
VIDEO_FILE_NAME = "video.mp4"
DEBUG_FILE_NAME = "debug.json"
NOTE_FILE_NAME = "note.json"
# 이슈 생성 표시 (서버·에이전트 도구 공통 > 중복 생성 방지)
ISSUE_MARKER_FILE_NAME = "issue.json"


class SessionNotFoundError(Exception):
    pass


def is_valid_session_id(session_id: str) -> bool:
    return bool(SESSION_ID_PATTERN.fullmatch(session_id))


def to_device_label(device: dict[str, Any]) -> str:
    """기기 정보 > 폴더 이름 조각 (모델명, 허용 문자 외 > -)"""
    model = str(device.get("model") or device.get("deviceModel") or "unknown")
    label = DEVICE_LABEL_DISALLOWED.sub("-", model).strip("-")[:DEVICE_LABEL_MAX_LENGTH]
    return label or "unknown"


class SessionStorage:
    def __init__(self, data_root: Path) -> None:
        self.data_root = data_root
        self._append_lock = threading.Lock()

    def create_session(self, session_metadata: dict[str, Any], now: datetime) -> tuple[str, Path]:
        """새 세션 id 발급 > 폴더 생성 > session.json 기록"""
        session_id = secrets.token_hex(8)
        device_label = to_device_label(session_metadata.get("device") or {})
        session_directory = (
            self.data_root / now.strftime("%Y%m%d") / f"{now.strftime('%H%M%S')}_{device_label}_{session_id}"
        )
        session_directory.mkdir(parents=True, exist_ok=False)
        record = {"sessionId": session_id, "createdAt": now.isoformat(), **session_metadata}
        self.write_json(session_directory / SESSION_FILE_NAME, record)
        return session_id, session_directory

    def find_session_directory(self, session_id: str) -> Path:
        """세션 id > 폴더 (날짜 폴더 아래 이름 끝이 _<id> 인 것)"""
        if not is_valid_session_id(session_id) or not self.data_root.is_dir():
            raise SessionNotFoundError(session_id)
        for day_directory in sorted(self.data_root.iterdir(), reverse=True):
            if not DAY_FOLDER_PATTERN.fullmatch(day_directory.name) or not day_directory.is_dir():
                continue
            for session_directory in day_directory.glob(f"*_{session_id}"):
                if session_directory.is_dir():
                    return session_directory
        raise SessionNotFoundError(session_id)

    def relative_session_path(self, session_directory: Path) -> str:
        return session_directory.relative_to(self.data_root).as_posix()

    def append_events(self, session_directory: Path, event_lines: list[dict[str, Any]], received_at: str) -> int:
        """이벤트 묶음 > events.ndjson 끝에 이어 쓰기 (줄마다 receivedAt)"""
        serialized_lines = [
            json.dumps({**event, "receivedAt": received_at}, ensure_ascii=False, separators=(",", ":"))
            for event in event_lines
        ]
        with self._append_lock, (session_directory / EVENTS_FILE_NAME).open("a", encoding="utf-8") as file:
            file.write("".join(f"{line}\n" for line in serialized_lines))
        return len(serialized_lines)

    def read_issue_marker(self, session_directory: Path) -> dict[str, Any] | None:
        marker_path = session_directory / ISSUE_MARKER_FILE_NAME
        if not marker_path.is_file():
            return None
        return json.loads(marker_path.read_text(encoding="utf-8"))

    def write_issue_marker(self, session_directory: Path, issue_url: str, created_by: str, now: datetime) -> None:
        self.write_json(
            session_directory / ISSUE_MARKER_FILE_NAME,
            {"issueUrl": issue_url, "createdBy": created_by, "createdAt": now.isoformat()},
        )

    def read_session_kind(self, session_directory: Path) -> str:
        """session.json 종류 (종류 도입 전 세션·읽기 실패는 manual)"""
        try:
            kind = self.read_json(session_directory / SESSION_FILE_NAME).get("kind")
        except (OSError, ValueError):
            return "manual"
        return kind if isinstance(kind, str) else "manual"

    def mark_bundle_complete(self, session_directory: Path, now: datetime) -> dict[str, Any]:
        """session.json 에 묶음 도착 시각 기록 > 갱신된 기록 반환"""
        session_record = self.read_json(session_directory / SESSION_FILE_NAME)
        session_record["bundleReceivedAt"] = now.isoformat()
        self.write_json(session_directory / SESSION_FILE_NAME, session_record)
        return session_record

    @staticmethod
    def read_json(path: Path) -> dict[str, Any]:
        return json.loads(path.read_text(encoding="utf-8"))

    @staticmethod
    def write_json(path: Path, record: dict[str, Any]) -> None:
        """임시 파일 > 이름 바꾸기 (쓰는 중 읽혀도 반쪽 파일 없음)"""
        temporary_path = path.with_name(f".{path.name}.tmp")
        temporary_path.write_text(json.dumps(record, ensure_ascii=False, indent=1), encoding="utf-8")
        temporary_path.replace(path)
