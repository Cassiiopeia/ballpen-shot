"""묶음 재전송 버전 보존 시험: 같은 세션 재전송 > 이전 debug·note 는 versions/ 보존, 최신은 루트(기존 구조), 기존 폴더 호환"""
from __future__ import annotations

import json
from datetime import timedelta
from pathlib import Path

from app.bundle_versions import list_archived_versions
from tests.conftest import FIXED_NOW, SESSION_PAYLOAD, build_client

VIDEO_PREFIX = b"\x00\x00\x00\x18ftypmp42"


def _create_session(client, auth_headers, settings) -> tuple[str, Path]:
    created = client.post("/v1/sessions", json=SESSION_PAYLOAD, headers=auth_headers).json()
    return created["session_id"], settings.data_root / created["session_path"]


def _send_bundle(client, auth_headers, session_id: str, memo: str, video_tail: bytes = b"a"):
    """메모·디버그 내용이 메모마다 다른 묶음 1건 전송"""
    files = {
        "video": ("whatever.mov", VIDEO_PREFIX + video_tail, "video/mp4"),
        "debug": ("debug.json", json.dumps({"totalMs": 5600, "memo": memo}).encode(), "application/json"),
        "note": ("note.json", json.dumps({"memo": memo, "points": []}).encode(), "application/json"),
    }
    response = client.post(f"/v1/sessions/{session_id}/bundle", files=files, headers=auth_headers)
    assert response.status_code == 200, response.text
    return response.json()


def _memo_of(path: Path) -> str:
    return json.loads(path.read_text(encoding="utf-8"))["memo"]


def test_first_bundle_is_version_1_and_creates_no_versions_folder(client, auth_headers, settings):
    session_id, session_directory = _create_session(client, auth_headers, settings)
    assert _send_bundle(client, auth_headers, session_id, "첫 메모")["bundle_version"] == 1
    assert not (session_directory / "versions").exists()


def test_resend_keeps_previous_memo_and_latest_stays_at_root(client, auth_headers, settings):
    session_id, session_directory = _create_session(client, auth_headers, settings)
    _send_bundle(client, auth_headers, session_id, "야 공의 궤적 곡선이 왜이래", video_tail=b"first")
    second = _send_bundle(client, auth_headers, session_id, "공이 내리꽂는게 보였잖아", video_tail=b"second")
    assert second["bundle_version"] == 2
    # 최신 판은 기존 위치 그대로 (기존 도구·이슈 본문 호환)
    assert _memo_of(session_directory / "note.json") == "공이 내리꽂는게 보였잖아"
    assert _memo_of(session_directory / "debug.json") == "공이 내리꽂는게 보였잖아"
    # 이전 판은 versions/v1_<받은 시각> (영상은 최신만 남김)
    archived = list_archived_versions(session_directory)
    assert [(number, folder.name) for number, folder in archived] == [(1, "v1_20261205-153012")]
    version_folder = archived[0][1]
    assert sorted(path.name for path in version_folder.iterdir()) == ["debug.json", "note.json"]
    assert _memo_of(version_folder / "note.json") == "야 공의 궤적 곡선이 왜이래"
    assert _memo_of(version_folder / "debug.json") == "야 공의 궤적 곡선이 왜이래"
    assert (session_directory / "video.mp4").read_bytes().endswith(b"second")


def test_versions_are_numbered_in_order_with_each_received_time(settings, auth_headers):
    clock = [FIXED_NOW]
    with build_client(settings, now_provider=lambda: clock[0]) as client:
        session_id, session_directory = _create_session(client, auth_headers, settings)
        received_versions = []
        for minutes, memo in ((0, "메모 A"), (10, "메모 B"), (95, "메모 C")):
            clock[0] = FIXED_NOW + timedelta(minutes=minutes)
            received_versions.append(_send_bundle(client, auth_headers, session_id, memo)["bundle_version"])
    assert received_versions == [1, 2, 3]
    archived = list_archived_versions(session_directory)
    # 보존 폴더 시각 = 그 판을 받은 시각 (A 15:30:12, B 15:40:12), 최신 C 는 루트
    assert [(number, folder.name) for number, folder in archived] == [(1, "v1_20261205-153012"), (2, "v2_20261205-154012")]
    assert [_memo_of(folder / "note.json") for _, folder in archived] == ["메모 A", "메모 B"]
    assert _memo_of(session_directory / "note.json") == "메모 C"


def test_same_content_resend_does_not_add_version(client, auth_headers, settings):
    session_id, session_directory = _create_session(client, auth_headers, settings)
    # 응답 유실로 앱이 같은 묶음을 다시 보낸 경우: 새 판 아님
    assert [_send_bundle(client, auth_headers, session_id, "같은 메모")["bundle_version"] for _ in range(3)] == [1, 1, 1]
    assert not (session_directory / "versions").exists()
    # 내용이 달라지면 그때부터 판 증가
    assert _send_bundle(client, auth_headers, session_id, "고친 메모")["bundle_version"] == 2
    assert [number for number, _ in list_archived_versions(session_directory)] == [1]


def test_session_from_before_versioning_archives_existing_files_as_version_1(client, auth_headers, settings):
    session_id, session_directory = _create_session(client, auth_headers, settings)
    # 버전 보존 도입 전 폴더: 루트에 debug·note 만 있고 versions/ 없음, session.json 에 이전 도착 시각
    (session_directory / "note.json").write_text(json.dumps({"memo": "도입 전 메모"}), encoding="utf-8")
    (session_directory / "debug.json").write_text(json.dumps({"memo": "도입 전 메모"}), encoding="utf-8")
    session_record = json.loads((session_directory / "session.json").read_text(encoding="utf-8"))
    session_record["bundleReceivedAt"] = "2026-12-04T09:00:00+09:00"
    (session_directory / "session.json").write_text(json.dumps(session_record), encoding="utf-8")
    assert _send_bundle(client, auth_headers, session_id, "도입 뒤 메모")["bundle_version"] == 2
    archived = list_archived_versions(session_directory)
    assert [folder.name for _, folder in archived] == ["v1_20261204-090000"]
    assert _memo_of(archived[0][1] / "note.json") == "도입 전 메모"
    assert _memo_of(session_directory / "note.json") == "도입 뒤 메모"


def test_missing_previous_received_time_falls_back_to_file_time(client, auth_headers, settings):
    session_id, session_directory = _create_session(client, auth_headers, settings)
    for name in ("note.json", "debug.json"):
        (session_directory / name).write_text(json.dumps({"memo": "옛 메모"}), encoding="utf-8")
    _send_bundle(client, auth_headers, session_id, "새 메모")
    (archived_number, archived_folder), = list_archived_versions(session_directory)
    assert archived_number == 1
    assert len(archived_folder.name.split("_", 1)[1]) == len("20261204-090000")


def test_rejected_resend_leaves_latest_and_versions_untouched(client, auth_headers, settings):
    session_id, session_directory = _create_session(client, auth_headers, settings)
    _send_bundle(client, auth_headers, session_id, "정상 메모")
    broken_files = {
        "video": ("x.mov", VIDEO_PREFIX, "video/mp4"),
        "debug": ("debug.json", b"{broken", "application/json"),
        "note": ("note.json", json.dumps({"memo": "깨진 전송"}).encode(), "application/json"),
    }
    assert client.post(f"/v1/sessions/{session_id}/bundle", files=broken_files, headers=auth_headers).status_code == 400
    assert _memo_of(session_directory / "note.json") == "정상 메모"
    assert not (session_directory / "versions").exists()
    assert not [path for path in session_directory.iterdir() if path.name.endswith(".part")]


def test_archived_version_listing_ignores_foreign_names_and_sorts_numerically(tmp_path):
    versions_directory = tmp_path / "versions"
    for name in ("v10_20261205-110000", "v2_20261205-100000", "notes", ".v3_20261205-120000.part", "v1_bad"):
        (versions_directory / name).mkdir(parents=True)
    (versions_directory / "v4_20261205-130000").write_text("not a folder")
    assert [(number, folder.name) for number, folder in list_archived_versions(tmp_path)] == [
        (2, "v2_20261205-100000"),
        (10, "v10_20261205-110000"),
    ]
    assert list_archived_versions(tmp_path / "absent") == []
