"""요청 검증·재전송 저장 계약 시험: contract/field_feedback_contract.json(앱 가짜 서버와 공유) <-> 서버 상수·기본 설정·실제 응답"""
from __future__ import annotations

import json
from pathlib import Path

import pytest

from app.bundle_versions import VERSIONED_FILE_NAMES, VERSIONS_DIRECTORY_NAME
from app.main import ACCEPTED_KINDS, ACCEPTED_MODES, DEFAULT_KIND, VIDEO_OPTIONAL_KINDS
from app.settings import Settings
from tests.conftest import SESSION_PAYLOAD

CONTRACT_PATH = Path(__file__).resolve().parents[1] / "contract" / "field_feedback_contract.json"
CONTRACT = json.loads(CONTRACT_PATH.read_text(encoding="utf-8"))
SESSION_CONTRACT = CONTRACT["createSession"]
EVENTS_CONTRACT = CONTRACT["postEvents"]
BUNDLE_CONTRACT = CONTRACT["uploadBundle"]
RESEND_CONTRACT = BUNDLE_CONTRACT["resend"]


def _default_settings() -> Settings:
    return Settings(data_root=Path("data"), app_tokens_file=Path("tokens"), github_env_file=Path("github.env"))


def test_contract_matches_server_constants_and_default_limits():
    default_settings = _default_settings()
    assert list(ACCEPTED_MODES) == SESSION_CONTRACT["acceptedModes"]
    assert list(ACCEPTED_KINDS) == SESSION_CONTRACT["acceptedKinds"]
    assert DEFAULT_KIND == SESSION_CONTRACT["defaultKind"]
    assert list(VIDEO_OPTIONAL_KINDS) == BUNDLE_CONTRACT["videoOptionalKinds"]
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


def test_resend_contract_matches_version_storage_constants():
    assert VERSIONS_DIRECTORY_NAME == RESEND_CONTRACT["versionsDirectoryName"]
    assert list(VERSIONED_FILE_NAMES) == RESEND_CONTRACT["versionedFileNames"]


def test_bundle_response_has_exactly_contract_keys_and_resend_keeps_previous_files(client, auth_headers, settings):
    created = client.post("/v1/sessions", json=SESSION_PAYLOAD, headers=auth_headers).json()
    session_directory = settings.data_root / created["session_path"]
    memos = ("첫 메모", "다시 보낸 메모")
    for memo in memos:
        files = {
            "video": ("v.mov", b"\x00\x00\x00\x18ftypmp42", "video/mp4"),
            "debug": ("debug.json", json.dumps({"memo": memo}).encode(), "application/json"),
            "note": ("note.json", json.dumps({"memo": memo}).encode(), "application/json"),
        }
        response = client.post(f"/v1/sessions/{created['session_id']}/bundle", files=files, headers=auth_headers)
        assert response.status_code == 200
        assert sorted(response.json()) == sorted(BUNDLE_CONTRACT["responseKeys"])
    # 계약의 보존 규칙: 이전 판의 파일 이름 전부가 versions/ 폴더에 있음
    (version_folder,) = (session_directory / RESEND_CONTRACT["versionsDirectoryName"]).iterdir()
    assert sorted(path.name for path in version_folder.iterdir()) == sorted(RESEND_CONTRACT["versionedFileNames"])


def test_session_kind_accepts_only_contract_kinds_and_defaults_to_manual(client, auth_headers, settings):
    for kind in SESSION_CONTRACT["acceptedKinds"]:
        created = client.post("/v1/sessions", json={**SESSION_PAYLOAD, "kind": kind}, headers=auth_headers)
        assert created.status_code == 201
        session_record = json.loads((settings.data_root / created.json()["session_path"] / "session.json").read_text())
        assert session_record["kind"] == kind
    created = client.post("/v1/sessions", json=SESSION_PAYLOAD, headers=auth_headers).json()
    assert json.loads((settings.data_root / created["session_path"] / "session.json").read_text())["kind"] == SESSION_CONTRACT["defaultKind"]
    for rejected_kind in ("auto", None, "AUTO_CRASH"):
        response = client.post("/v1/sessions", json={**SESSION_PAYLOAD, "kind": rejected_kind}, headers=auth_headers)
        assert response.status_code == 400
        assert response.json()["error"] == "invalid_field"


@pytest.mark.parametrize("kind", ["manual", *BUNDLE_CONTRACT["videoOptionalKinds"]])
def test_bundle_without_video_only_for_video_optional_kinds(client, auth_headers, kind):
    session_id = client.post("/v1/sessions", json={**SESSION_PAYLOAD, "kind": kind}, headers=auth_headers).json()["session_id"]
    files = {
        "debug": ("debug.json", b"{}", "application/json"),
        "note": ("note.json", b"{}", "application/json"),
    }
    response = client.post(f"/v1/sessions/{session_id}/bundle", files=files, headers=auth_headers)
    expected_status = 200 if kind in BUNDLE_CONTRACT["videoOptionalKinds"] else 400
    assert response.status_code == expected_status
