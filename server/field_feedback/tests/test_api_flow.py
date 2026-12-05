"""API 흐름 시험: 인증, 세션 > 이벤트 > 묶음, 입력 검증, 크기 제한, 요청 수 제한, 이슈 상태"""
from __future__ import annotations

import json
from pathlib import Path

from tests.conftest import SESSION_PAYLOAD, TEST_TOKEN, build_client, with_settings

NOTE = {"memo": "두 번째 샷 @someone 착지 틀림", "points": [{"timeMs": 3200, "memo": "여기 임팩트"}]}
DEBUG = {"stageMilliseconds": {"sound": 120, "ballModel": 5400}, "totalMs": 5600, "result": {"confirmedShots": [{}], "possibleShots": []}}


def _create_session(client, auth_headers) -> dict:
    response = client.post("/v1/sessions", json=SESSION_PAYLOAD, headers=auth_headers)
    assert response.status_code == 201, response.text
    return response.json()


def _bundle_files(video_bytes: bytes = b"\x00\x00\x00\x18ftypmp42fake") -> dict:
    return {
        "video": ("whatever.mov", video_bytes, "video/mp4"),
        "debug": ("debug.json", json.dumps(DEBUG).encode(), "application/json"),
        "note": ("note.json", json.dumps(NOTE).encode(), "application/json"),
    }


def test_health_needs_no_token(client):
    assert client.get("/v1/health").json() == {"status": "ok"}


def test_requests_without_valid_token_are_401(client):
    assert client.post("/v1/sessions", json=SESSION_PAYLOAD).status_code == 401
    wrong = {"Authorization": "Bearer wrong-token-0123456789abcdefgh"}
    response = client.post("/v1/sessions", json=SESSION_PAYLOAD, headers=wrong)
    assert response.status_code == 401
    assert response.json()["error"] == "unauthorized"


def test_session_events_bundle_flow_writes_fixed_files(client, auth_headers, settings):
    created = _create_session(client, auth_headers)
    session_id = created["session_id"]
    assert len(session_id) == 16
    # 폴더 이름: 날짜/시각_기기_세션id
    assert created["session_path"] == f"20261205/153012_iPhone15-2_{session_id}"
    session_directory = settings.data_root / created["session_path"]

    ndjson = "\n".join(json.dumps(event) for event in (
        {"type": "stage_start", "stage": "sound", "t": 0},
        {"type": "progress", "progress": 0.4, "t": 10000},
        {"type": "stall", "stage": "ballModel", "unit": "chunk 12", "t": 45000},
    ))
    response = client.post(f"/v1/sessions/{session_id}/events", content=ndjson, headers={**auth_headers, "Content-Type": "application/x-ndjson"})
    assert response.json() == {"accepted": 3}

    response = client.post(f"/v1/sessions/{session_id}/bundle", files=_bundle_files(), headers=auth_headers)
    assert response.status_code == 200, response.text
    assert response.json()["issue_status"] == "disabled"
    assert response.json()["issue_url"] is None
    names = sorted(path.name for path in session_directory.iterdir())
    assert names == ["debug.json", "events.ndjson", "note.json", "session.json", "video.mp4"]
    assert (session_directory / "video.mp4").read_bytes().startswith(b"\x00\x00\x00\x18ftyp")
    events = [json.loads(line) for line in (session_directory / "events.ndjson").read_text().splitlines()]
    assert all("receivedAt" in event for event in events)
    assert "bundleReceivedAt" in json.loads((session_directory / "session.json").read_text())


def test_invalid_inputs_are_400_or_404(client, auth_headers):
    assert client.post("/v1/sessions", json={**SESSION_PAYLOAD, "mode": "turbo"}, headers=auth_headers).status_code == 400
    assert client.post("/v1/sessions", content=b"[1,2]", headers=auth_headers).status_code == 400
    # 경로 이동·형식 밖 세션 id 는 찾지 않음
    for bad_id in ("..%2F..%2Fetc", "ABCDEF0123456789", "0123"):
        assert client.post(f"/v1/sessions/{bad_id}/events", content=b"{}", headers=auth_headers).status_code == 404
    session_id = _create_session(client, auth_headers)["session_id"]
    assert client.post(f"/v1/sessions/{session_id}/events", content=b"not json", headers=auth_headers).status_code == 400
    assert client.post(f"/v1/sessions/{session_id}/events", content=b"[1]", headers=auth_headers).status_code == 400


def test_bundle_rejects_missing_unknown_and_bad_json_parts(client, auth_headers, settings):
    created = _create_session(client, auth_headers)
    session_id = created["session_id"]
    files = _bundle_files()
    del files["note"]
    assert client.post(f"/v1/sessions/{session_id}/bundle", files=files, headers=auth_headers).status_code == 400
    files = {**_bundle_files(), "../../evil": ("x", b"1", "text/plain")}
    assert client.post(f"/v1/sessions/{session_id}/bundle", files=files, headers=auth_headers).status_code == 400
    files = {**_bundle_files(), "debug": ("debug.json", b"{broken", "application/json")}
    assert client.post(f"/v1/sessions/{session_id}/bundle", files=files, headers=auth_headers).status_code == 400
    # 실패한 묶음은 파일·임시 파일을 남기지 않음
    leftover = sorted(path.name for path in (settings.data_root / created["session_path"]).iterdir())
    assert leftover == ["session.json"]


def test_oversized_video_and_declared_length_are_413(client, auth_headers, settings):
    session_id = _create_session(client, auth_headers)["session_id"]
    too_big = b"0" * (settings.max_video_bytes + 1)
    response = client.post(f"/v1/sessions/{session_id}/bundle", files=_bundle_files(too_big), headers=auth_headers)
    assert response.status_code == 413
    declared = {**auth_headers, "Content-Length": str(settings.max_bundle_request_bytes + 1), "Content-Type": "multipart/form-data; boundary=x"}
    response = client.post(f"/v1/sessions/{session_id}/bundle", content=b"--x--", headers=declared)
    assert response.status_code == 413
    big_events = b"{}\n" * (settings.max_events_lines_per_request + 1)
    assert client.post(f"/v1/sessions/{session_id}/events", content=big_events, headers=auth_headers).status_code == 413


def test_rate_limits_return_429_with_retry_after(settings):
    with build_client(with_settings(settings, unauthorized_per_window=3)) as client:
        statuses = [client.post("/v1/sessions", json=SESSION_PAYLOAD).status_code for _ in range(5)]
        assert statuses[:3] == [401, 401, 401]
        assert statuses[3] == 429
    with build_client(with_settings(settings, token_requests_per_window=2)) as client:
        headers = {"Authorization": f"Bearer {TEST_TOKEN}"}
        statuses = [client.post("/v1/sessions", json=SESSION_PAYLOAD, headers=headers).status_code for _ in range(3)]
        assert statuses == [201, 201, 429]


def test_token_file_change_rotates_tokens_without_restart(client, auth_headers, settings):
    assert client.post("/v1/sessions", json=SESSION_PAYLOAD, headers=auth_headers).status_code == 201
    new_token = "rotated-token-abcdefghijklmnopqrstu"
    settings.app_tokens_file.write_text(f"{new_token}\n", encoding="utf-8")
    import os
    os.utime(settings.app_tokens_file, (1, 1))
    assert client.post("/v1/sessions", json=SESSION_PAYLOAD, headers=auth_headers).status_code == 401
    rotated = {"Authorization": f"Bearer {new_token}"}
    assert client.post("/v1/sessions", json=SESSION_PAYLOAD, headers=rotated).status_code == 201


def test_bundle_retry_returns_existing_issue_without_new_one(client, auth_headers, settings):
    created = _create_session(client, auth_headers)
    session_directory = Path(settings.data_root) / created["session_path"]
    (session_directory / "issue.json").write_text(json.dumps({"issueUrl": "https://github.com/x/y/issues/9"}))
    response = client.post(f"/v1/sessions/{created['session_id']}/bundle", files=_bundle_files(), headers=auth_headers)
    assert response.json()["issue_status"] == "exists"
    assert response.json()["issue_url"] == "https://github.com/x/y/issues/9"


def test_bundle_creates_issue_once_when_token_file_present(client, auth_headers, settings, monkeypatch):
    from app.github_issue_client import GithubIssueClient

    created_titles = []

    def fake_create_issue(self, title, body):
        created_titles.append(title)
        assert "field-feedback/" in body and "video" not in title
        return "https://github.com/Cassiiopeia/ballpen-shot/issues/999"

    monkeypatch.setattr(GithubIssueClient, "create_issue", fake_create_issue)
    settings.github_env_file.write_text("GITHUB_ISSUE_TOKEN=github_pat_fake\n", encoding="utf-8")
    created = _create_session(client, auth_headers)
    url = f"/v1/sessions/{created['session_id']}/bundle"
    first = client.post(url, files=_bundle_files(), headers=auth_headers).json()
    second = client.post(url, files=_bundle_files(), headers=auth_headers).json()
    assert first["issue_status"] == "created" and second["issue_status"] == "exists"
    assert len(created_titles) == 1
    marker = json.loads((settings.data_root / created["session_path"] / "issue.json").read_text())
    assert marker["createdBy"] == "server"
