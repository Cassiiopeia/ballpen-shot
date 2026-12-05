"""요청 검증 계약 시험: contract/field_feedback_contract.json(앱 가짜 서버와 공유) <-> 서버 상수·기본 설정·실제 응답"""
from __future__ import annotations

import json
from pathlib import Path

import pytest

from app.main import ACCEPTED_MODES
from app.settings import Settings
from tests.conftest import SESSION_PAYLOAD

CONTRACT_PATH = Path(__file__).resolve().parents[1] / "contract" / "field_feedback_contract.json"
CONTRACT = json.loads(CONTRACT_PATH.read_text(encoding="utf-8"))
SESSION_CONTRACT = CONTRACT["createSession"]
EVENTS_CONTRACT = CONTRACT["postEvents"]
BUNDLE_CONTRACT = CONTRACT["uploadBundle"]


def _default_settings() -> Settings:
    return Settings(data_root=Path("data"), app_tokens_file=Path("tokens"), github_env_file=Path("github.env"))


def test_contract_matches_server_constants_and_default_limits():
    default_settings = _default_settings()
    assert list(ACCEPTED_MODES) == SESSION_CONTRACT["acceptedModes"]
    assert default_settings.max_session_request_bytes == SESSION_CONTRACT["maximumRequestBytes"]
    assert default_settings.max_events_request_bytes == EVENTS_CONTRACT["maximumRequestBytes"]
    assert default_settings.max_events_lines_per_request == EVENTS_CONTRACT["maximumLinesPerRequest"]
    assert default_settings.max_video_bytes == BUNDLE_CONTRACT["maximumVideoBytes"]
    assert default_settings.max_debug_bytes == BUNDLE_CONTRACT["maximumDebugBytes"]
    assert default_settings.max_note_bytes == BUNDLE_CONTRACT["maximumNoteBytes"]


@pytest.mark.parametrize("object_field", SESSION_CONTRACT["objectFields"])
def test_session_object_field_must_be_object(client, auth_headers, object_field):
    # 있으면 null 포함 객체가 아니면 거절
    for non_object_value in ("text", None, [1]):
        response = client.post("/v1/sessions", json={**SESSION_PAYLOAD, object_field: non_object_value}, headers=auth_headers)
        assert response.status_code == 400
        assert sorted(response.json()) == sorted(CONTRACT["errorResponseKeys"])
        assert response.json()["error"] == "invalid_field"


def test_session_mode_accepts_only_contract_modes(client, auth_headers):
    for mode in SESSION_CONTRACT["acceptedModes"]:
        assert client.post("/v1/sessions", json={**SESSION_PAYLOAD, "mode": mode}, headers=auth_headers).status_code == 201
    for rejected_mode in ("unknown", None, "FAST"):
        response = client.post("/v1/sessions", json={**SESSION_PAYLOAD, "mode": rejected_mode}, headers=auth_headers)
        assert response.status_code == 400
        assert response.json()["error"] == "invalid_field"


def test_session_object_fields_may_be_missing(client, auth_headers):
    response = client.post("/v1/sessions", json={"mode": SESSION_CONTRACT["acceptedModes"][0]}, headers=auth_headers)
    assert response.status_code == 201


def test_session_request_over_contract_bytes_is_413(client, auth_headers):
    oversized_payload = {**SESSION_PAYLOAD, "video_meta": {"fileName": "x" * SESSION_CONTRACT["maximumRequestBytes"]}}
    response = client.post("/v1/sessions", json=oversized_payload, headers=auth_headers)
    assert response.status_code == 413
    assert response.json()["error"] == "payload_too_large"


def test_events_over_contract_lines_is_413(client, auth_headers):
    session_id = client.post("/v1/sessions", json=SESSION_PAYLOAD, headers=auth_headers).json()["session_id"]
    lines_over_limit = "\n".join('{"t":0}' for _ in range(EVENTS_CONTRACT["maximumLinesPerRequest"] + 1))
    response = client.post(f"/v1/sessions/{session_id}/events", content=lines_over_limit, headers=auth_headers)
    assert response.status_code == 413
    assert response.json()["error"] == "too_many_lines"
    lines_at_limit = "\n".join('{"t":0}' for _ in range(EVENTS_CONTRACT["maximumLinesPerRequest"]))
    response = client.post(f"/v1/sessions/{session_id}/events", content=lines_at_limit, headers=auth_headers)
    assert response.json() == {"accepted": EVENTS_CONTRACT["maximumLinesPerRequest"]}
