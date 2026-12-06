"""묶음 재전송 버전 보존: 최신 판은 세션 폴더 루트(기존 구조 그대로), 이전 판은 versions/ 아래 보관
구조: {세션}/versions/v{번호}_{받은 시각 yyyyMMdd-HHmmss}/{debug.json, note.json} (영상은 세션당 1개라 최신만)"""
from __future__ import annotations

import filecmp
import re
import shutil
from datetime import datetime
from pathlib import Path

from app.session_storage import DEBUG_FILE_NAME, NOTE_FILE_NAME, SESSION_FILE_NAME, SessionStorage

# 계약 파일(uploadBundle.resend)과 같은 값 (서버 시험이 단언)
VERSIONS_DIRECTORY_NAME = "versions"
# 재전송마다 보존하는 파일 (메모·디버그 데이터, 영상은 같은 세션이면 같은 파일이라 300MB 중복 보관 안 함)
VERSIONED_FILE_NAMES = (DEBUG_FILE_NAME, NOTE_FILE_NAME)
VERSION_FOLDER_PATTERN = re.compile(r"^v(\d+)_(\d{8}-\d{6})$")
VERSION_TIME_FORMAT = "%Y%m%d-%H%M%S"


def list_archived_versions(session_directory: Path) -> list[tuple[int, Path]]:
    """보존된 이전 판 > (번호, 폴더) 번호순 (이름 형식 밖 폴더·임시 폴더는 무시)"""
    versions_directory = session_directory / VERSIONS_DIRECTORY_NAME
    if not versions_directory.is_dir():
        return []
    archived: list[tuple[int, Path]] = []
    for folder in versions_directory.iterdir():
        matched = VERSION_FOLDER_PATTERN.fullmatch(folder.name)
        if matched and folder.is_dir():
            archived.append((int(matched.group(1)), folder))
    return sorted(archived)


def archive_previous_version(session_directory: Path, incoming_paths: dict[str, Path]) -> int:
    """새 묶음 승격 직전 호출: 지금 루트 판 > versions/ 에 복사 > 새 묶음의 판 번호
    첫 전송이거나 내용이 같은 재전송(응답 유실 재시도)이면 보존하지 않음"""
    archived = list_archived_versions(session_directory)
    current_version_number = (archived[-1][0] if archived else 0) + 1
    current_paths = {name: session_directory / name for name in VERSIONED_FILE_NAMES if (session_directory / name).is_file()}
    if not current_paths:
        return current_version_number
    if _is_same_content(current_paths, incoming_paths):
        return current_version_number
    _copy_into_version_folder(session_directory, current_version_number, current_paths)
    return current_version_number + 1


def _is_same_content(current_paths: dict[str, Path], incoming_paths: dict[str, Path]) -> bool:
    """두 파일 모두 바이트까지 같을 때만 같은 묶음"""
    return set(current_paths) == set(incoming_paths) and all(
        filecmp.cmp(current_paths[name], incoming_paths[name], shallow=False) for name in current_paths
    )


def _copy_into_version_folder(session_directory: Path, version_number: int, current_paths: dict[str, Path]) -> None:
    """루트 판 복사 (임시 폴더 > 이름 바꾸기, 복사 중 끊겨도 반쪽 판이 목록에 안 보임, 루트 파일은 그대로 두어 유실 없음)"""
    version_folder = session_directory / VERSIONS_DIRECTORY_NAME / f"v{version_number}_{_format_previous_received_time(session_directory, current_paths)}"
    temporary_folder = version_folder.with_name(f".{version_folder.name}.part")
    shutil.rmtree(temporary_folder, ignore_errors=True)
    temporary_folder.mkdir(parents=True)
    for name, path in current_paths.items():
        shutil.copy2(path, temporary_folder / name)
    temporary_folder.replace(version_folder)


def _format_previous_received_time(session_directory: Path, current_paths: dict[str, Path]) -> str:
    """이전 판을 받은 시각: session.json bundleReceivedAt (갱신 전 값), 없으면 파일 수정 시각"""
    try:
        received_at = datetime.fromisoformat(SessionStorage.read_json(session_directory / SESSION_FILE_NAME)["bundleReceivedAt"])
    except (OSError, ValueError, KeyError, TypeError):
        received_at = datetime.fromtimestamp(max(path.stat().st_mtime for path in current_paths.values())).astimezone()
    return received_at.strftime(VERSION_TIME_FORMAT)
