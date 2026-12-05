"""요청 관문: 오류 응답 형식, 접속 IP·토큰 검사·요청 수 제한, 크기 제한 본문 읽기"""
from __future__ import annotations

import json
from typing import Any

from fastapi import Request
from fastapi.responses import JSONResponse

from app.rate_limiter import RateLimiter, resolve_client_address
from app.settings import Settings
from app.token_store import TokenStore, hash_token

BEARER_PREFIX = "bearer "
# 토큰 요청 수 키에 쓰는 해시 앞부분 길이 (토큰 자체는 메모리에도 키로 두지 않음)
TOKEN_KEY_HASH_LENGTH = 16


class ApiError(Exception):
    """오류 응답: {"error": code, "detail": 짧은 설명} + 상태 코드"""

    def __init__(self, status_code: int, code: str, detail: str = "", headers: dict[str, str] | None = None) -> None:
        super().__init__(code)
        self.status_code = status_code
        self.code = code
        self.detail = detail
        self.headers = headers or {}


def to_error_response(error: ApiError) -> JSONResponse:
    return JSONResponse(
        status_code=error.status_code,
        content={"error": error.code, "detail": error.detail},
        headers=error.headers,
    )


def _raise_if_rate_limited(rate_limiter: RateLimiter, key: str, limit: int, window_seconds: int) -> None:
    retry_after = rate_limiter.retry_after_seconds(key, limit, window_seconds)
    if retry_after:
        raise ApiError(429, "rate_limited", "too many requests", {"Retry-After": str(retry_after)})


def client_address_of(request: Request) -> str:
    peer_address = request.client.host if request.client else None
    return resolve_client_address(request.headers.get("x-forwarded-for"), peer_address)


def authorize_request(request: Request, settings: Settings, token_store: TokenStore, rate_limiter: RateLimiter) -> str:
    """IP 요청 수 > 토큰 검사(실패도 IP별 횟수 제한) > 토큰 요청 수 > 토큰 키 반환"""
    client_address = client_address_of(request)
    _raise_if_rate_limited(rate_limiter, f"ip:{client_address}", settings.ip_requests_per_window, settings.rate_window_seconds)
    authorization = request.headers.get("authorization", "")
    presented_token = authorization[len(BEARER_PREFIX):].strip() if authorization.lower().startswith(BEARER_PREFIX) else None
    if not token_store.is_valid_token(presented_token):
        _raise_if_rate_limited(
            rate_limiter, f"unauthorized:{client_address}", settings.unauthorized_per_window, settings.rate_window_seconds
        )
        raise ApiError(401, "unauthorized", "valid bearer token required", {"WWW-Authenticate": "Bearer"})
    token_key = f"token:{hash_token(presented_token or '')[:TOKEN_KEY_HASH_LENGTH]}"
    _raise_if_rate_limited(rate_limiter, token_key, settings.token_requests_per_window, settings.rate_window_seconds)
    return token_key


def reject_if_declared_too_large(request: Request, max_bytes: int) -> None:
    """Content-Length 선언이 한도를 넘으면 본문 받기 전에 413"""
    declared_length = request.headers.get("content-length")
    if declared_length is None:
        return
    if not declared_length.isdigit():
        raise ApiError(400, "invalid_content_length")
    if int(declared_length) > max_bytes:
        raise ApiError(413, "payload_too_large", f"limit {max_bytes} bytes")


async def read_limited_body(request: Request, max_bytes: int) -> bytes:
    """본문 읽기 (선언·실제 크기 모두 한도 검사)"""
    reject_if_declared_too_large(request, max_bytes)
    received = bytearray()
    async for chunk in request.stream():
        received += chunk
        if len(received) > max_bytes:
            raise ApiError(413, "payload_too_large", f"limit {max_bytes} bytes")
    return bytes(received)


async def read_json_object(request: Request, max_bytes: int) -> dict[str, Any]:
    body = await read_limited_body(request, max_bytes)
    try:
        parsed = json.loads(body.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        raise ApiError(400, "invalid_json") from None
    if not isinstance(parsed, dict):
        raise ApiError(400, "invalid_json", "object required")
    return parsed


def parse_event_lines(body: bytes, max_lines: int) -> list[dict[str, Any]]:
    """ndjson 본문 > 이벤트 객체 목록 (빈 줄 무시, 줄마다 JSON 객체)"""
    try:
        text = body.decode("utf-8")
    except UnicodeDecodeError:
        raise ApiError(400, "invalid_ndjson", "utf-8 required") from None
    raw_lines = [line for line in text.splitlines() if line.strip()]
    if len(raw_lines) > max_lines:
        raise ApiError(413, "too_many_lines", f"limit {max_lines} lines")
    events: list[dict[str, Any]] = []
    for line_number, line in enumerate(raw_lines, start=1):
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            raise ApiError(400, "invalid_ndjson", f"line {line_number}") from None
        if not isinstance(event, dict):
            raise ApiError(400, "invalid_ndjson", f"line {line_number} must be object")
        events.append(event)
    return events
