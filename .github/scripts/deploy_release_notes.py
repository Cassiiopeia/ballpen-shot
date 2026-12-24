#!/usr/bin/env python3
"""배포 워크플로(Firebase, Play, TestFlight) 공통 릴리스 노트 해석: CHANGELOG > 배포 PR 본문 > 커밋 목록 > 고정 문구
고정 문구로 조용히 넘어가지 않고, 2단계부터는 ::warning:: 을 남긴다. 노트 때문에 배포를 막지 않음.
예외: --require-user-notes 를 준 심사 실행에 이용자용 문구가 없으면 exit 1.

  deploy_release_notes.py resolve --version V --output FILE [--fallback-text T]

해석 순서 4단계
  1. CHANGELOG.json 의 해당 버전 항목
  2. 현재 커밋(GITHUB_SHA)에 연결된 병합된 배포 PR 본문 > CHANGELOG.json 에 기록(작업 트리만, 커밋 안 함) > 1단계 재시도
     (배포 PR 본문이 CHANGELOG 에 아직 안 들어갔거나, 빌드 버전이 PR 시점 버전과 어긋난 경우)
  3. 직전 배포 브랜치 이후 커밋 제목 목록
  4. 고정 문구
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import tempfile
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

SCRIPTS_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPTS_DIRECTORY))
import test_build_notes  # noqa: E402  커밋 제목 정리 함수 재사용
from changelog_manager import _is_store_text_optional  # noqa: E402  store_only·고정 문구 실행 판정

DEPLOY_BRANCH_DEFAULT = "deploy"
GITHUB_API_TIMEOUT_SECONDS = 15
MAX_FALLBACK_COMMIT_LINES = 30


def _warn(message: str) -> None:
    print(f"::warning title=Release notes::{message}")


def _run_changelog_manager(arguments: list[str], extra_env: dict | None = None) -> subprocess.CompletedProcess:
    return subprocess.run([sys.executable, str(SCRIPTS_DIRECTORY / "changelog_manager.py"), *arguments],
                          capture_output=True, text=True, env={**os.environ, **(extra_env or {})})


def export_changelog_notes(version: str, output_path: Path) -> bool:
    """CHANGELOG 의 version 항목 > output_path (없으면 False)"""
    _run_changelog_manager(["export", "--version", version, "--strict", "--output", str(output_path)])
    return output_path.exists() and output_path.stat().st_size > 0


def fetch_merged_deploy_pull_request(commit_sha: str) -> dict | None:
    """commit_sha 에 연결된 병합 PR 중 가장 최근 것 (토큰 없음/API 실패 > None)"""
    token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    repository = os.environ.get("GITHUB_REPOSITORY")
    if not (token and repository and commit_sha):
        return None
    request = urllib.request.Request(
        f"https://api.github.com/repos/{repository}/commits/{commit_sha}/pulls",
        headers={"Authorization": f"token {token}", "Accept": "application/vnd.github+json"})
    try:
        with urllib.request.urlopen(request, timeout=GITHUB_API_TIMEOUT_SECONDS) as response:
            pull_requests = json.load(response)
    except Exception as error:  # 네트워크·권한 실패는 다음 단계로
        print(f"[release notes] pull request lookup failed : {error}")
        return None
    merged = [pull for pull in pull_requests if pull.get("merged_at") and (pull.get("body") or "").strip()]
    merged.sort(key=lambda pull: pull["merged_at"], reverse=True)
    return merged[0] if merged else None


def record_pull_request_body(version: str, pull_request: dict) -> bool:
    """PR 본문 > CHANGELOG.json 항목 (작업 트리만 수정, 파싱 결과가 비면 False)"""
    with tempfile.TemporaryDirectory() as temporary_directory:
        body_path = Path(temporary_directory) / "pr_body.md"
        body_path.write_text(pull_request["body"], encoding="utf-8")
        now = datetime.now(timezone.utc)
        result = _run_changelog_manager(["update-from-summary"], {
            "VERSION": version, "PROJECT_TYPE": os.environ.get("PROJECT_TYPE", "flutter"),
            "PROJECT_TYPES": os.environ.get("PROJECT_TYPE", "flutter"),
            "TODAY": now.strftime("%Y-%m-%d"), "TIMESTAMP": now.strftime("%Y-%m-%dT%H:%M:%SZ"),
            "PR_NUMBER": str(pull_request.get("number", "")), "PR_BODY_PATH": str(body_path)})
    return result.returncode == 0


def collect_commit_lines(deploy_branch: str) -> list[str]:
    """origin/deploy..HEAD 커밋 제목 (배포 직후라 비면 최근 20개)"""
    lines = test_build_notes.collect_branch_changes(".", "HEAD", f"origin/{deploy_branch}")
    if not lines:
        log = subprocess.run(["git", "log", "--no-merges", "--format=%s", "-n", "20"],
                             capture_output=True, text=True).stdout
        for subject in log.splitlines():
            if subject.strip() and not test_build_notes._SKIPPED_SUBJECT.search(subject):
                line = test_build_notes.to_change_line(subject)
                if line and line not in lines:
                    lines.append(line)
    return lines[:MAX_FALLBACK_COMMIT_LINES]


def to_store_text(output_path: Path, source: str, fallback_text: str) -> bool:
    """스토어용: 사용자에게 보일 줄만 남김. 커밋 목록은 개발 문구라 통째로 버림"""
    from store_notes import plain_store_text
    text = "" if source == "commits" else plain_store_text(output_path.read_text(encoding="utf-8"))
    output_path.write_text((text or fallback_text) + "\n", encoding="utf-8")
    return bool(text)


def resolve_release_notes(version: str, output_path: Path, fallback_text: str, deploy_branch: str) -> str:
    """노트 해석 후 output_path 에 기록, 사용한 출처 이름 반환 (changelog / pull_request / commits / fixed_text)"""
    # 1단계 CHANGELOG
    if export_changelog_notes(version, output_path):
        return "changelog"

    # 2단계 배포 PR 본문
    _warn(f"CHANGELOG has no entry for v{version}, looking up the merged deploy PR body")
    pull_request = fetch_merged_deploy_pull_request(os.environ.get("GITHUB_SHA", ""))
    if pull_request and record_pull_request_body(version, pull_request) and export_changelog_notes(version, output_path):
        print(f"[release notes] used the body of PR #{pull_request.get('number')} for v{version}")
        return "pull_request"

    # 3단계 커밋 목록
    commit_lines = collect_commit_lines(deploy_branch)
    if commit_lines:
        _warn(f"No release notes for v{version} in CHANGELOG or a deploy PR, using the commit list")
        output_path.write_text(f"버전 {version} 업데이트\n\n" + "\n".join(f"- {line}" for line in commit_lines) + "\n",
                               encoding="utf-8")
        return "commits"

    # 4단계 고정 문구 (경고와 함께)
    _warn(f"No release notes found for v{version}, using the fixed text")
    output_path.write_text(fallback_text + "\n", encoding="utf-8")
    return "fixed_text"


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description="Resolve deploy release notes")
    sub = parser.add_subparsers(dest="command", required=True)
    resolve = sub.add_parser("resolve")
    resolve.add_argument("--version", required=True)
    resolve.add_argument("--output", required=True)
    resolve.add_argument("--fallback-text", default="")
    resolve.add_argument("--deploy-branch", default=DEPLOY_BRANCH_DEFAULT)
    resolve.add_argument("--store", action="store_true", help="스토어용 사용자 문구만 남김")
    resolve.add_argument("--require-user-notes", action="store_true",
                         help="--store 에서 고정 문구만 남으면 실패 (store_only·고정 문구 실행은 통과)")
    args = parser.parse_args(argv)
    output_path = Path(args.output)
    try:
        source = resolve_release_notes(args.version, output_path, args.fallback_text or f"v{args.version}", args.deploy_branch)
    except Exception as error:  # 노트 때문에 배포를 막지 않음
        _warn(f"release notes resolution failed ({error}), using the fixed text")
        output_path.write_text((args.fallback_text or f"v{args.version}") + "\n", encoding="utf-8")
        source = "fixed_text"
    has_user_notes = source != "fixed_text"
    if args.store and has_user_notes:
        has_user_notes = to_store_text(output_path, source, args.fallback_text or f"v{args.version}")
    # 심사 실행은 고정 문구로 대신하지 않음 (빌드 전에 중단)
    if args.store and args.require_user_notes and not has_user_notes and not _is_store_text_optional():
        print(f"::error::v{args.version} has no release notes for users in CHANGELOG or in the release PR. "
              "Add release notes to the release PR or set STORE_WHATS_NEW_OVERRIDE.", file=sys.stderr)
        return 1
    print(json.dumps({"ok": True, "source": source, "output": str(output_path)}, ensure_ascii=False))
    # 호출 워크플로가 GITHUB_OUTPUT 으로 읽을 수 있게 출처를 별도 출력
    github_output = os.environ.get("GITHUB_OUTPUT")
    if github_output:
        with open(github_output, "a", encoding="utf-8") as handle:
            handle.write(f"notes_source={source}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
