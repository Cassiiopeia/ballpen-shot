"""GitHub 이슈 생성: env 파일(GITHUB_ISSUE_TOKEN=...)에 전용 토큰이 있을 때만 켜짐
토큰은 요청마다 파일에서 읽음 > 파일 교체만으로 켜기·끄기·교체 (재시작 불필요), 로그에 토큰 출력 금지"""
from __future__ import annotations

import json
import urllib.error
import urllib.request
from pathlib import Path

GITHUB_API_BASE_URL = "https://api.github.com"
TOKEN_KEY = "GITHUB_ISSUE_TOKEN"
REQUEST_TIMEOUT_SECONDS = 20


class IssueCreationError(Exception):
    pass


def read_issue_token(github_env_file: Path) -> str | None:
    """env 파일 > 토큰 (파일 없음·키 없음·빈 값이면 None = 이슈 생성 끔)"""
    try:
        content = github_env_file.read_text(encoding="utf-8")
    except (FileNotFoundError, PermissionError, IsADirectoryError):
        return None
    for raw_line in content.splitlines():
        key, separator, value = raw_line.strip().partition("=")
        if separator and key.strip() == TOKEN_KEY:
            token = value.strip().strip("'\"")
            return token or None
    return None


class GithubIssueClient:
    def __init__(self, github_env_file: Path, repository: str, label: str) -> None:
        self._github_env_file = github_env_file
        self._repository = repository
        self._label = label

    def is_enabled(self) -> bool:
        return read_issue_token(self._github_env_file) is not None

    def create_issue(self, title: str, body: str) -> str:
        """이슈 생성 > html_url (라벨 `현장 피드백`)"""
        token = read_issue_token(self._github_env_file)
        if token is None:
            raise IssueCreationError("issue creation disabled")
        payload = json.dumps({"title": title, "body": body, "labels": [self._label]}).encode("utf-8")
        request = urllib.request.Request(
            f"{GITHUB_API_BASE_URL}/repos/{self._repository}/issues",
            data=payload,
            method="POST",
            headers={
                "Authorization": f"Bearer {token}",
                "Accept": "application/vnd.github+json",
                "X-GitHub-Api-Version": "2022-11-28",
                "Content-Type": "application/json",
                "User-Agent": "ballpen-shot-field-feedback",
            },
        )
        try:
            with urllib.request.urlopen(request, timeout=REQUEST_TIMEOUT_SECONDS) as response:
                return json.loads(response.read().decode("utf-8"))["html_url"]
        except urllib.error.HTTPError as error:
            # 상태 코드만 남김 (응답 본문·토큰 미포함)
            raise IssueCreationError(f"github status {error.code}") from None
        except (urllib.error.URLError, TimeoutError, KeyError, ValueError) as error:
            raise IssueCreationError(type(error).__name__) from None
