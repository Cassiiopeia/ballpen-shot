"""현장 피드백 서버 설정: 환경변수 > Settings (비밀값은 경로만 받고 값은 파일에서 읽음)"""
from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path

MEGABYTE = 1024 * 1024


def _read_int(name: str, default: int) -> int:
    raw_value = os.environ.get(name, "").strip()
    return int(raw_value) if raw_value else default


@dataclass(frozen=True)
class Settings:
    # 세션 저장 루트: {data_root}/YYYYMMDD/HHmmss_<기기>_<세션id>/
    data_root: Path
    # 앱 토큰 파일: 한 줄에 하나 (sha256:<hex> 또는 평문), 파일이 바뀌면 다시 읽음 > 재시작 없이 교체
    app_tokens_file: Path
    # 이슈 생성 전용 env 파일: GITHUB_ISSUE_TOKEN=... (없거나 비면 이슈 생성 끔)
    github_env_file: Path
    github_repository: str = "Cassiiopeia/ballpen-shot"
    github_issue_label: str = "현장 피드백"
    # 크기 제한 (바이트)
    max_video_bytes: int = 300 * MEGABYTE
    max_debug_bytes: int = 20 * MEGABYTE
    max_note_bytes: int = 1 * MEGABYTE
    max_session_request_bytes: int = 64 * 1024
    max_events_request_bytes: int = 1 * MEGABYTE
    max_events_lines_per_request: int = 1000
    # 보관 기간 (일), 정리 주기 (초)
    retention_days: int = 30
    retention_interval_seconds: int = 6 * 60 * 60
    # 요청 수 제한: (횟수, 창 길이 초)
    ip_requests_per_window: int = 240
    token_requests_per_window: int = 600
    rate_window_seconds: int = 60
    bundle_uploads_per_hour: int = 30
    unauthorized_per_window: int = 20
    # 남은 디스크가 이보다 적으면 업로드 거부 (507)
    minimum_free_disk_bytes: int = 5 * 1024 * MEGABYTE

    @property
    def max_bundle_request_bytes(self) -> int:
        # 파트 합계 + multipart 경계·헤더 여유 1MB
        return self.max_video_bytes + self.max_debug_bytes + self.max_note_bytes + MEGABYTE


def load_settings_from_environment() -> Settings:
    """환경변수 > Settings (값이 없으면 컨테이너 기본 경로)"""
    return Settings(
        data_root=Path(os.environ.get("FIELD_FEEDBACK_DATA_ROOT", "/data")),
        app_tokens_file=Path(os.environ.get("FIELD_FEEDBACK_TOKENS_FILE", "/config/app_tokens")),
        github_env_file=Path(os.environ.get("FIELD_FEEDBACK_GITHUB_ENV_FILE", "/config/github.env")),
        github_repository=os.environ.get("FIELD_FEEDBACK_GITHUB_REPOSITORY", "Cassiiopeia/ballpen-shot"),
        max_video_bytes=_read_int("FIELD_FEEDBACK_MAX_VIDEO_MB", 300) * MEGABYTE,
        retention_days=_read_int("FIELD_FEEDBACK_RETENTION_DAYS", 30),
    )
