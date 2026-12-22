"""API 흐름 시험: 인증, 세션 > 이벤트 > 묶음, 입력 검증, 크기 제한, 요청 수 제한, 이슈 상태"""
from __future__ import annotations

import json

from tests.conftest import SESSION_PAYLOAD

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


def test_requests_without_valid_token_are_401(client):
    assert client.post("/v1/sessions", json=SESSION_PAYLOAD).status_code == 401
    wrong = {"Authorization": "Bearer wrong-token-0123456789abcdefgh"}
    response = client.post("/v1/sessions", json=SESSION_PAYLOAD, headers=wrong)
    assert response.status_code == 401
    assert response.json()["error"] == "unauthorized"


def test_token_file_change_rotates_tokens_without_restart(client, auth_headers, settings):
    assert client.post("/v1/sessions", json=SESSION_PAYLOAD, headers=auth_headers).status_code == 201
    new_token = "rotated-token-abcdefghijklmnopqrstu"
    settings.app_tokens_file.write_text(f"{new_token}\n", encoding="utf-8")
    import os
    os.utime(settings.app_tokens_file, (1, 1))
    assert client.post("/v1/sessions", json=SESSION_PAYLOAD, headers=auth_headers).status_code == 401
    rotated = {"Authorization": f"Bearer {new_token}"}
    assert client.post("/v1/sessions", json=SESSION_PAYLOAD, headers=rotated).status_code == 201
