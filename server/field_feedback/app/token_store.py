"""앱 토큰 검사: 토큰 파일(한 줄에 하나, sha256:<hex> 또는 평문) > 요청 토큰 sha256 비교
파일 수정 시각이 바뀌면 다시 읽음 > 토큰 교체·추가에 재시작 불필요"""
from __future__ import annotations

import hashlib
import hmac
import threading
from pathlib import Path

HASHED_TOKEN_PREFIX = "sha256:"
# 너무 짧은 토큰은 설정 실수로 보고 무시
MINIMUM_TOKEN_LENGTH = 24


def hash_token(token: str) -> str:
    """토큰 > sha256 hex"""
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


class TokenStore:
    def __init__(self, tokens_file: Path) -> None:
        self._tokens_file = tokens_file
        self._lock = threading.Lock()
        self._loaded_modified_time: float | None = None
        self._token_hashes: tuple[str, ...] = ()

    def is_valid_token(self, presented_token: str | None) -> bool:
        """요청 토큰이 등록된 토큰 중 하나인지 (상수 시간 비교)"""
        if not presented_token or len(presented_token) < MINIMUM_TOKEN_LENGTH:
            return False
        presented_hash = hash_token(presented_token)
        matched = False
        for registered_hash in self._current_token_hashes():
            # 모든 항목 비교 (일치 위치에 따른 시간 차 방지)
            matched |= hmac.compare_digest(presented_hash, registered_hash)
        return matched

    def has_any_token(self) -> bool:
        return bool(self._current_token_hashes())

    def _current_token_hashes(self) -> tuple[str, ...]:
        try:
            modified_time = self._tokens_file.stat().st_mtime
        except FileNotFoundError:
            return ()
        with self._lock:
            if modified_time != self._loaded_modified_time:
                self._token_hashes = self._read_token_hashes()
                self._loaded_modified_time = modified_time
            return self._token_hashes

    def _read_token_hashes(self) -> tuple[str, ...]:
        token_hashes: list[str] = []
        for raw_line in self._tokens_file.read_text(encoding="utf-8").splitlines():
            line = raw_line.strip()
            # 빈 줄·주석 건너뜀
            if not line or line.startswith("#"):
                continue
            if line.startswith(HASHED_TOKEN_PREFIX):
                token_hashes.append(line[len(HASHED_TOKEN_PREFIX):].lower())
            elif len(line) >= MINIMUM_TOKEN_LENGTH:
                token_hashes.append(hash_token(line))
        return tuple(token_hashes)
