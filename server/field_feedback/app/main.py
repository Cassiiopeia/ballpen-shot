"""현장 피드백 업로드 서버: 세션 생성 > 진행 이벤트 이어 쓰기 > 묶음 업로드(재전송은 이전 판 보존) > 이슈 보고
테스트 빌드 앱 전용, Bearer 토큰·요청 수·크기 제한, 30일 지난 날짜 폴더 자동 삭제
세션 종류 3개: manual 의견 보내기, auto_crash 비정상 종료 자동 전송, auto_failure 분석 실패 자동 전송 (자동 전송은 영상 생략 가능)"""
from __future__ import annotations

import logging
import shutil
import time
from collections.abc import Callable
from contextlib import asynccontextmanager
from datetime import datetime

from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse

from app.bundle_receiver import BundleRejectedError, BundleTooLargeError, receive_bundle
from app.github_issue_client import GithubIssueClient
from app.issue_reporter import report_bundle_issue
from app.rate_limiter import RateLimiter
from app.request_guard import (
    ApiError,
    authorize_request,
    parse_event_lines,
    read_json_object,
    read_limited_body,
    reject_if_declared_too_large,
    to_error_response,
)
from app.retention import start_retention_thread
from app.session_storage import SessionNotFoundError, SessionStorage
from app.settings import Settings, load_settings_from_environment
from app.token_store import TokenStore

logger = logging.getLogger("field_feedback")
SECONDS_PER_HOUR = 3600
ACCEPTED_MODES = ("quickest", "fast", "best")
# 세션 종류 (없으면 manual), 영상 없이 묶음을 받는 종류 (데이터 요금 때문에 자동 전송은 기본 영상 제외)
ACCEPTED_KINDS = ("manual", "auto_crash", "auto_failure")
DEFAULT_KIND = "manual"
VIDEO_OPTIONAL_KINDS = ("auto_crash", "auto_failure")


def _local_now() -> datetime:
    return datetime.now().astimezone()


def create_app(
    settings: Settings | None = None,
    now_provider: Callable[[], datetime] = _local_now,
    is_retention_thread_started: bool = True,
) -> FastAPI:
    settings = settings or load_settings_from_environment()
    # 로그 형식 1회 설정 (uvicorn 접근 로그는 끄고 아래 미들웨어 로그만 사용)
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
    storage = SessionStorage(settings.data_root)
    token_store = TokenStore(settings.app_tokens_file)
    rate_limiter = RateLimiter()
    issue_client = GithubIssueClient(settings.github_env_file, settings.github_repository, settings.github_issue_label)

    @asynccontextmanager
    async def lifespan(_: FastAPI):
        settings.data_root.mkdir(parents=True, exist_ok=True)
        stop_signal = None
        if is_retention_thread_started:
            stop_signal = start_retention_thread(
                settings.data_root, settings.retention_days, settings.retention_interval_seconds
            )
        logger.info(
            "[startup] tokens %s, issue creation %s",
            "loaded" if token_store.has_any_token() else "missing",
            "enabled" if issue_client.is_enabled() else "disabled",
        )
        yield
        if stop_signal is not None:
            stop_signal.set()

    app = FastAPI(title="ballpen-shot field feedback", lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)

    @app.exception_handler(ApiError)
    async def handle_api_error(_: Request, error: ApiError) -> JSONResponse:
        return to_error_response(error)

    @app.middleware("http")
    async def log_request(request: Request, call_next):
        # 메서드·경로·상태·시간만 기록 (헤더·본문·토큰 미기록)
        started = time.monotonic()
        response = await call_next(request)
        elapsed_milliseconds = (time.monotonic() - started) * 1000
        logger.info("[request] %s %s : %s %.0fms", request.method, request.url.path[:120], response.status_code, elapsed_milliseconds)
        return response

    def find_session_or_404(session_id: str):
        try:
            return storage.find_session_directory(session_id)
        except SessionNotFoundError:
            raise ApiError(404, "session_not_found") from None

    @app.get("/v1/health")
    async def health() -> dict[str, str]:
        return {"status": "ok"}

    @app.post("/v1/sessions", status_code=201)
    async def create_session(request: Request) -> dict[str, str]:
        authorize_request(request, settings, token_store, rate_limiter)
        payload = await read_json_object(request, settings.max_session_request_bytes)
        # 입력 검증 (객체 3개, 방식 3종, 종류 3종)
        for key in ("device", "app", "video_meta"):
            if not isinstance(payload.get(key, {}), dict):
                raise ApiError(400, "invalid_field", f"{key} must be object")
        if payload.get("mode") not in ACCEPTED_MODES:
            raise ApiError(400, "invalid_field", f"mode must be one of {','.join(ACCEPTED_MODES)}")
        kind = payload.get("kind", DEFAULT_KIND)
        if kind not in ACCEPTED_KINDS:
            raise ApiError(400, "invalid_field", f"kind must be one of {','.join(ACCEPTED_KINDS)}")
        metadata = {key: payload.get(key) or {} for key in ("device", "app", "video_meta")}
        metadata["mode"] = payload["mode"]
        metadata["kind"] = kind
        session_id, session_directory = storage.create_session(metadata, now_provider())
        return {"session_id": session_id, "session_path": storage.relative_session_path(session_directory)}

    @app.post("/v1/sessions/{session_id}/events")
    async def append_events(session_id: str, request: Request) -> dict[str, int]:
        authorize_request(request, settings, token_store, rate_limiter)
        session_directory = find_session_or_404(session_id)
        body = await read_limited_body(request, settings.max_events_request_bytes)
        events = parse_event_lines(body, settings.max_events_lines_per_request)
        accepted = storage.append_events(session_directory, events, now_provider().isoformat())
        return {"accepted": accepted}

    @app.post("/v1/sessions/{session_id}/bundle")
    async def upload_bundle(session_id: str, request: Request) -> dict:
        token_key = authorize_request(request, settings, token_store, rate_limiter)
        session_directory = find_session_or_404(session_id)
        # 순서: 크기 선언 > 시간당 묶음 수 > 디스크 여유 > 수신
        reject_if_declared_too_large(request, settings.max_bundle_request_bytes)
        retry_after = rate_limiter.retry_after_seconds(f"bundle:{token_key}", settings.bundle_uploads_per_hour, SECONDS_PER_HOUR)
        if retry_after:
            raise ApiError(429, "rate_limited", "too many bundles", {"Retry-After": str(retry_after)})
        if shutil.disk_usage(settings.data_root).free < settings.minimum_free_disk_bytes:
            raise ApiError(507, "insufficient_storage")
        try:
            received_bundle = await receive_bundle(
                request.stream(),
                request.headers.get("content-type", ""),
                session_directory,
                settings.max_video_bytes,
                settings.max_debug_bytes,
                settings.max_note_bytes,
                is_video_required=storage.read_session_kind(session_directory) not in VIDEO_OPTIONAL_KINDS,
            )
        except BundleTooLargeError as error:
            raise ApiError(413, "payload_too_large", f"{error} over limit") from None
        except BundleRejectedError as error:
            raise ApiError(400, "invalid_bundle", str(error)[:120]) from None
        storage.mark_bundle_complete(session_directory, now_provider())
        logger.info("[bundle] received : session %s : v%d : %s", session_id, received_bundle.version_number, ",".join(received_bundle.file_names))
        issue_url, issue_status = report_bundle_issue(storage, session_directory, issue_client, now_provider())
        return {
            "issue_url": issue_url,
            "issue_status": issue_status,
            "session_path": storage.relative_session_path(session_directory),
            "bundle_version": received_bundle.version_number,
        }

    return app
