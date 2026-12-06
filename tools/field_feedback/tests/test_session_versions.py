"""재전송 판 시험: 목록 스크립트(NAS 쪽 파이썬)의 판 집계, 표 표시, 받기에서 최신·이전 판 선택"""
from __future__ import annotations

import json
import subprocess
import sys
from datetime import date
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import session_commands  # noqa: E402
from session_commands import (  # noqa: E402
    VERSION_FOLDER_PATTERN,
    VERSIONS_DIRECTORY_NAME,
    format_version_lines,
    parse_archived_version_folders,
    print_session_table,
    select_archived_versions_to_fetch,
)

SESSION_ID = "564cb4f2fdd062d1"
LEGACY_SESSION_ID = "0123456789abcdef"


def _write_json(path: Path, record: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(record, ensure_ascii=False), encoding="utf-8")


def _build_data_root(tmp_path: Path) -> Path:
    day_directory = tmp_path / date.today().strftime("%Y%m%d")
    resent = day_directory / f"020924_iPhone15-4_{SESSION_ID}"
    _write_json(resent / "session.json", {"mode": "best", "kind": "auto_crash", "bundleReceivedAt": "2026-12-06T03:04:00+09:00"})
    _write_json(resent / "note.json", {"memo": "여기에 지금 공이 내리꽂는게 보였잖아"})
    _write_json(resent / VERSIONS_DIRECTORY_NAME / "v1_20261206-022000" / "note.json", {"memo": "야 공의 궤적 곡선이 왜이래"})
    _write_json(resent / VERSIONS_DIRECTORY_NAME / "v1_20261206-022000" / "debug.json", {})
    # 숫자 정렬 확인용 (v10 이 v2 보다 뒤) + 형식 밖 폴더는 무시
    _write_json(resent / VERSIONS_DIRECTORY_NAME / "v10_20261206-030000" / "note.json", {"memo": "열 번째"})
    (resent / VERSIONS_DIRECTORY_NAME / "scratch").mkdir()
    legacy = day_directory / f"010101_SM-S918N_{LEGACY_SESSION_ID}"
    _write_json(legacy / "session.json", {"mode": "fast", "bundleReceivedAt": "2026-12-06T01:05:00+09:00"})
    _write_json(legacy / "note.json", {"memo": "옛 세션"})
    return tmp_path


def _run_list_script(data_root: Path) -> list[dict]:
    completed = subprocess.run(
        [sys.executable, "-I", "-c", session_commands._REMOTE_LIST_SCRIPT, str(data_root), "7",
         VERSIONS_DIRECTORY_NAME, VERSION_FOLDER_PATTERN.pattern],
        capture_output=True, text=True, check=True,
    )
    return json.loads(completed.stdout)


def test_list_script_counts_versions_and_keeps_legacy_sessions_plain(tmp_path):
    rows = {row["sessionId"]: row for row in _run_list_script(_build_data_root(tmp_path))}
    resent, legacy = rows[SESSION_ID], rows[LEGACY_SESSION_ID]
    # 이전 판 v1, v10 > 최신은 v11 (번호는 숫자 순서, 형식 밖 폴더 무시)
    assert [version["version"] for version in resent["previousVersions"]] == [1, 10]
    assert resent["previousVersions"][0] == {"version": 1, "receivedAt": "20261206-022000", "memo": "야 공의 궤적 곡선이 왜이래"}
    assert resent["latestVersion"] == 11
    assert resent["latestReceivedAt"] == "20261206-030400"
    assert resent["latestMemo"] == "여기에 지금 공이 내리꽂는게 보였잖아"
    # versions/ 없는 기존 세션: 판 1, 이전 판 없음
    assert legacy["latestVersion"] == 1 and legacy["previousVersions"] == []
    # 종류: 자동 전송 세션은 그 종류, 종류 없는 옛 세션은 manual
    assert resent["kind"] == "auto_crash" and legacy["kind"] == "manual"


def test_table_shows_version_lines_only_for_resent_sessions(tmp_path, capsys):
    print_session_table(_run_list_script(_build_data_root(tmp_path)))
    output_lines = capsys.readouterr().out.splitlines()
    resent_index = next(index for index, line in enumerate(output_lines) if SESSION_ID in line)
    assert "v11" in output_lines[resent_index] and "자동:종료" in output_lines[resent_index]
    assert output_lines[resent_index + 1].strip().startswith("v1  20261206-022000  야 공의 궤적 곡선이 왜이래")
    assert output_lines[resent_index + 3].strip().endswith("(최신)")
    legacy_index = next(index for index, line in enumerate(output_lines) if LEGACY_SESSION_ID in line)
    # 재전송 없는 세션은 판 줄 없음 (다음 줄은 다른 세션 행)
    assert "v1" in output_lines[legacy_index] and "의견" in output_lines[legacy_index]
    assert not output_lines[legacy_index + 1].startswith("    v")
    assert format_version_lines({"previousVersions": []}) == []


def test_parse_archived_version_folders_ignores_other_names():
    assert parse_archived_version_folders(["v2_20261206-030000", "v1_20261206-020000", "scratch", "v3_bad"]) == {
        1: "v1_20261206-020000",
        2: "v2_20261206-030000",
    }


@pytest.mark.parametrize(
    ("requested_version", "is_every_version_included", "expected_versions"),
    [
        (None, False, []),  # 기본: 최신만 (이전 판은 받지 않음)
        (3, False, []),  # 지정한 판이 최신이면 세션 루트가 이미 그 판
        (1, False, [1]),
        (None, True, [1, 2]),
        (1, True, [1, 2]),  # 전부 받기가 우선
    ],
)
def test_select_archived_versions_to_fetch(requested_version, is_every_version_included, expected_versions):
    archived_folders = {1: "v1_20261206-020000", 2: "v2_20261206-030000"}
    assert select_archived_versions_to_fetch(archived_folders, requested_version, is_every_version_included) == expected_versions


def test_select_archived_versions_rejects_unknown_version():
    with pytest.raises(SystemExit, match="v9"):
        select_archived_versions_to_fetch({1: "v1_20261206-020000"}, 9, False)
    # 재전송 없는 세션(이전 판 없음)은 최신 v1 만 있음
    assert select_archived_versions_to_fetch({}, 1, False) == []


def test_fetch_session_gets_latest_by_default_and_previous_versions_on_request(tmp_path, monkeypatch, capsys):
    remote_session = f"{session_commands.NAS_DATA_ROOT}/20261206/020924_iPhone15-4_{SESSION_ID}"
    remote_listings = {
        remote_session: "session.json events.ndjson debug.json note.json video.mp4 issue.json versions",
        f"{remote_session}/versions": "v1_20261206-022000 v2_20261206-030000",
        f"{remote_session}/versions/v1_20261206-022000": "debug.json note.json",
        f"{remote_session}/versions/v2_20261206-030000": "debug.json note.json",
    }
    copied: list[tuple[list[str], Path]] = []
    monkeypatch.setattr(session_commands, "resolve_session_path", lambda credential, session_id: f"20261206/020924_iPhone15-4_{SESSION_ID}")
    monkeypatch.setattr(session_commands, "run_remote", lambda credential, command: remote_listings[command.removeprefix("ls ").strip("'")])

    def fake_copy_from_nas(credential, remote_paths, local_directory) -> None:
        local_directory.mkdir(parents=True, exist_ok=True)  # 실제 copy_from_nas 와 같음
        copied.append((remote_paths, local_directory))

    monkeypatch.setattr(session_commands, "copy_from_nas", fake_copy_from_nas)

    def fetch(**options) -> Path:
        copied.clear()
        return session_commands.fetch_session(None, SESSION_ID, tmp_path, is_video_included=False, **options)

    latest_directory = fetch()
    # 기본: 세션 루트(최신) 파일만, 영상 제외
    assert len(copied) == 1 and copied[0][1] == latest_directory
    assert [path.rsplit("/", 1)[1] for path in copied[0][0]] == ["session.json", "events.ndjson", "debug.json", "note.json", "issue.json"]
    assert "previous v1, v2 " in capsys.readouterr().err

    fetch(requested_version=1)
    assert [local_directory for _, local_directory in copied] == [latest_directory, latest_directory / "versions" / "v1_20261206-022000"]
    assert [path.rsplit("/", 1)[1] for path in copied[1][0]] == ["debug.json", "note.json"]

    fetch(is_every_version_included=True)
    assert [local_directory.name for _, local_directory in copied][1:] == ["v1_20261206-022000", "v2_20261206-030000"]

    with pytest.raises(SystemExit):
        fetch(requested_version=9)
    assert (latest_directory / ".nas_path").read_text(encoding="utf-8").endswith(SESSION_ID)
