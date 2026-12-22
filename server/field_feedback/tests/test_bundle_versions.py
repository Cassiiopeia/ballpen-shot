"""묶음 재전송 버전 보존 시험: 같은 세션 재전송 > 이전 debug·note 는 versions/ 보존, 최신은 루트(기존 구조), 기존 폴더 호환"""
from __future__ import annotations

import json
from pathlib import Path

from app.bundle_versions import list_archived_versions
from tests.conftest import SESSION_PAYLOAD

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
