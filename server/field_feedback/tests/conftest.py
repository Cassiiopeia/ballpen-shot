"""시험 공통: 임시 폴더 설정 > 앱·클라이언트, 시험 토큰"""
from __future__ import annotations

import sys
from dataclasses import replace
from datetime import datetime, timezone, timedelta
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.main import create_app  # noqa: E402
from app.settings import MEGABYTE, Settings  # noqa: E402
from app.token_store import hash_token  # noqa: E402

TEST_TOKEN = "test-token-0123456789abcdefghij"
FIXED_NOW = datetime(2026, 12, 5, 15, 30, 12, tzinfo=timezone(timedelta(hours=9)))


@pytest.fixture
def settings(tmp_path: Path) -> Settings:
    config_directory = tmp_path / "config"
    config_directory.mkdir()
    # 토큰 파일은 해시 형식으로 저장 (서버에 평문을 두지 않는 운영 방식과 같게)
    (config_directory / "app_tokens").write_text(f"# test\nsha256:{hash_token(TEST_TOKEN)}\n", encoding="utf-8")
    return Settings(
        data_root=tmp_path / "data",
        app_tokens_file=config_directory / "app_tokens",
        github_env_file=config_directory / "github.env",
        max_video_bytes=1 * MEGABYTE,
        max_debug_bytes=64 * 1024,
        max_note_bytes=16 * 1024,
        minimum_free_disk_bytes=0,
    )


def build_client(settings: Settings, now_provider=lambda: FIXED_NOW) -> TestClient:
    return TestClient(create_app(settings, now_provider=now_provider, is_retention_thread_started=False))


@pytest.fixture
def client(settings: Settings) -> TestClient:
    with build_client(settings) as test_client:
        yield test_client


@pytest.fixture
def auth_headers() -> dict[str, str]:
    return {"Authorization": f"Bearer {TEST_TOKEN}"}


def with_settings(settings: Settings, **changes) -> Settings:
    return replace(settings, **changes)


SESSION_PAYLOAD = {
    "device": {"model": "iPhone15,2", "os": "iOS", "osVersion": "27.1", "cpuCores": 6},
    "app": {"version": "0.34.0", "buildNumber": "92379918", "commit": "06906a5", "flavor": "dev"},
    "video_meta": {"fileName": "IMG_0001.MOV", "durationMs": 8200, "width": 1920, "height": 1080, "fps": 60},
    "mode": "best",
}
