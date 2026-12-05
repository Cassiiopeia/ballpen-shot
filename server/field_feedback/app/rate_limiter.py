"""요청 수 제한: 키(IP·토큰·묶음)별 고정 창 안 횟수 > 넘으면 다시 시도까지 남은 초 반환
메모리 보관 (컨테이너 1개 전제), 오래된 키는 주기적으로 비움"""
from __future__ import annotations

import ipaddress
import threading
import time
from collections.abc import Callable

# 키 정리 주기 (호출 횟수)
CLEANUP_EVERY_CALLS = 1000


class RateLimiter:
    def __init__(self, clock: Callable[[], float] = time.monotonic) -> None:
        self._clock = clock
        self._lock = threading.Lock()
        # 키 > (창 시작 시각, 창 안 횟수, 창 길이 초)
        self._windows: dict[str, tuple[float, int, int]] = {}
        self._calls_since_cleanup = 0

    def retry_after_seconds(self, key: str, limit: int, window_seconds: int) -> int:
        """이번 요청을 세고, 한도 안이면 0, 넘으면 창이 끝날 때까지 남은 초"""
        now = self._clock()
        with self._lock:
            self._cleanup_expired_windows(now)
            window_start, count, _ = self._windows.get(key, (now, 0, window_seconds))
            if now - window_start >= window_seconds:
                window_start, count = now, 0
            count += 1
            self._windows[key] = (window_start, count, window_seconds)
            if count <= limit:
                return 0
            return max(1, int(window_start + window_seconds - now) + 1)

    def _cleanup_expired_windows(self, now: float) -> None:
        self._calls_since_cleanup += 1
        if self._calls_since_cleanup < CLEANUP_EVERY_CALLS:
            return
        self._calls_since_cleanup = 0
        expired_keys = [
            key for key, (start, _, window) in self._windows.items() if now - start >= window
        ]
        for key in expired_keys:
            del self._windows[key]


def _is_public_address(address_text: str) -> bool:
    try:
        address = ipaddress.ip_address(address_text)
    except ValueError:
        return False
    return not (address.is_private or address.is_loopback or address.is_link_local)


def resolve_client_address(forwarded_for: str | None, peer_address: str | None) -> str:
    """실제 접속 IP: X-Forwarded-For 오른쪽부터 첫 공인 IP (DSM 프록시가 끝에 붙인 값)
    클라이언트가 앞쪽에 넣은 위조값은 오른쪽부터 읽어 무시, 공인 IP가 없으면(같은 망) 가장 오른쪽 값 > 접속 상대"""
    entries = [entry.strip() for entry in (forwarded_for or "").split(",") if entry.strip()]
    for entry in reversed(entries):
        if _is_public_address(entry):
            return entry
    if entries:
        return entries[-1]
    return peer_address or "unknown"
