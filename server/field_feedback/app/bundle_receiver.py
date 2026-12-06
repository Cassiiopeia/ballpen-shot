"""묶음 업로드 수신: multipart 스트림 > 파트별 고정 파일 이름으로 바로 디스크 기록 (메모리·임시 사본 없음)
파트 3개: video > video.mp4, debug(.json) > debug.json, note(.json) > note.json (자동 전송 세션은 video 생략 가능)
파트별 크기 제한, 모르는 파트·중복 파트 거부, JSON 파트는 파싱 확인, 실패 시 쓰던 파일 삭제, 재전송이면 이전 debug·note 보존"""
from __future__ import annotations

import json
from collections.abc import AsyncIterator
from dataclasses import dataclass, field
from pathlib import Path
from typing import BinaryIO

from python_multipart.multipart import MultipartParser, parse_options_header
from starlette.concurrency import run_in_threadpool

from app.bundle_versions import VERSIONED_FILE_NAMES, archive_previous_version
from app.session_storage import DEBUG_FILE_NAME, NOTE_FILE_NAME, VIDEO_FILE_NAME


class BundleRejectedError(Exception):
    """잘못된 묶음 (400)"""


class BundleTooLargeError(Exception):
    """파트 크기 초과 (413)"""


@dataclass(frozen=True)
class ReceivedBundle:
    file_names: list[str]
    # 이 묶음의 판 번호 (첫 전송 1, 내용이 다른 재전송마다 +1)
    version_number: int


@dataclass
class _PartTarget:
    file_name: str
    max_bytes: int
    is_json: bool


@dataclass
class _ReceiveState:
    header_field: bytearray = field(default_factory=bytearray)
    header_value: bytearray = field(default_factory=bytearray)
    part_name: str | None = None
    target: _PartTarget | None = None
    output_file: BinaryIO | None = None
    written_bytes: int = 0
    received_file_names: list[str] = field(default_factory=list)


def _part_targets(max_video_bytes: int, max_debug_bytes: int, max_note_bytes: int) -> dict[str, _PartTarget]:
    video = _PartTarget(VIDEO_FILE_NAME, max_video_bytes, is_json=False)
    debug = _PartTarget(DEBUG_FILE_NAME, max_debug_bytes, is_json=True)
    note = _PartTarget(NOTE_FILE_NAME, max_note_bytes, is_json=True)
    return {"video": video, "debug": debug, "debug.json": debug, "note": note, "note.json": note}


def _partial_path(session_directory: Path, file_name: str) -> Path:
    return session_directory / f".{file_name}.part"


async def receive_bundle(
    body_chunks: AsyncIterator[bytes],
    content_type_header: str,
    session_directory: Path,
    max_video_bytes: int,
    max_debug_bytes: int,
    max_note_bytes: int,
    is_video_required: bool = True,
) -> ReceivedBundle:
    """multipart 본문 > 세션 폴더에 video.mp4·debug.json·note.json > 받은 파일 이름 목록 + 판 번호"""
    boundary = _read_boundary(content_type_header)
    targets = _part_targets(max_video_bytes, max_debug_bytes, max_note_bytes)
    state = _ReceiveState()
    parser = MultipartParser(boundary, _build_callbacks(state, targets, session_directory))
    try:
        async for chunk in body_chunks:
            await run_in_threadpool(parser.write, chunk)
        parser.finalize()
        _require_all_parts(state, is_video_required)
        await run_in_threadpool(_validate_json_parts, session_directory, targets)
        # 승격 직전: 지금 루트 판 > versions/ 보존 (검증을 통과한 묶음일 때만, 실패한 전송은 기존 판을 건드리지 않음)
        version_number = archive_previous_version(
            session_directory, {name: _partial_path(session_directory, name) for name in VERSIONED_FILE_NAMES}
        )
        _promote_partial_files(session_directory, state.received_file_names)
        return ReceivedBundle(state.received_file_names, version_number)
    finally:
        # 실패 경로: 열린 파일 닫기 + 남은 .part 삭제 (성공·실패 공통)
        if state.output_file is not None:
            state.output_file.close()
        for file_name in {target.file_name for target in targets.values()}:
            _partial_path(session_directory, file_name).unlink(missing_ok=True)


def _read_boundary(content_type_header: str) -> bytes:
    content_type, parameters = parse_options_header(content_type_header)
    boundary = parameters.get(b"boundary")
    if content_type != b"multipart/form-data" or not boundary:
        raise BundleRejectedError("multipart/form-data with boundary required")
    return boundary


def _build_callbacks(state: _ReceiveState, targets: dict[str, _PartTarget], session_directory: Path) -> dict:
    def on_part_begin() -> None:
        state.part_name, state.target, state.written_bytes = None, None, 0

    def on_header_field(data: bytes, start: int, end: int) -> None:
        state.header_field += data[start:end]

    def on_header_value(data: bytes, start: int, end: int) -> None:
        state.header_value += data[start:end]

    def on_header_end() -> None:
        # Content-Disposition 의 name 만 사용 (파일 이름은 무시 > 저장 이름 고정)
        if bytes(state.header_field).lower() == b"content-disposition":
            _, parameters = parse_options_header(bytes(state.header_value))
            state.part_name = parameters.get(b"name", b"").decode("utf-8", "replace")
        state.header_field.clear()
        state.header_value.clear()

    def on_headers_finished() -> None:
        target = targets.get(state.part_name or "")
        if target is None:
            raise BundleRejectedError(f"unknown part : {(state.part_name or '')[:40]}")
        if target.file_name in state.received_file_names:
            raise BundleRejectedError(f"duplicate part : {target.file_name}")
        state.target = target
        state.output_file = _partial_path(session_directory, target.file_name).open("wb")

    def on_part_data(data: bytes, start: int, end: int) -> None:
        state.written_bytes += end - start
        if state.target is not None and state.written_bytes > state.target.max_bytes:
            raise BundleTooLargeError(state.target.file_name)
        if state.output_file is not None:
            state.output_file.write(data[start:end])

    def on_part_end() -> None:
        if state.output_file is not None and state.target is not None:
            state.output_file.close()
            state.output_file = None
            state.received_file_names.append(state.target.file_name)

    return {
        "on_part_begin": on_part_begin,
        "on_header_field": on_header_field,
        "on_header_value": on_header_value,
        "on_header_end": on_header_end,
        "on_headers_finished": on_headers_finished,
        "on_part_data": on_part_data,
        "on_part_end": on_part_end,
    }


def _require_all_parts(state: _ReceiveState, is_video_required: bool) -> None:
    required_file_names = {DEBUG_FILE_NAME, NOTE_FILE_NAME} | ({VIDEO_FILE_NAME} if is_video_required else set())
    missing = required_file_names - set(state.received_file_names)
    if missing:
        raise BundleRejectedError(f"missing parts : {','.join(sorted(missing))}")


def _validate_json_parts(session_directory: Path, targets: dict[str, _PartTarget]) -> None:
    for target in {target.file_name: target for target in targets.values() if target.is_json}.values():
        try:
            parsed = json.loads(_partial_path(session_directory, target.file_name).read_text(encoding="utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as error:
            raise BundleRejectedError(f"invalid json : {target.file_name}") from error
        if not isinstance(parsed, dict):
            raise BundleRejectedError(f"json object required : {target.file_name}")


def _promote_partial_files(session_directory: Path, file_names: list[str]) -> None:
    """.part > 최종 이름 (루트 파일은 항상 최신 판, 이전 판은 승격 직전에 보존됨)"""
    for file_name in file_names:
        _partial_path(session_directory, file_name).replace(session_directory / file_name)
