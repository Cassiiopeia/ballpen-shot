"""NAS 서버 배포·토큰 관리: 서버 코드 묶음 > NAS 업로드 > compose 빌드·기동, 앱 토큰 발급·교체
NAS 구조: {서버 폴더}/docker-compose.yml, src/(server/field_feedback 사본), config/(app_tokens·github.env, 700/600), .env(호스트 이름)
로컬 비밀 파일: ~/.projectops/field_feedback_token (평문 한 줄, 600), ~/.projectops/field_feedback_url"""
from __future__ import annotations

import hashlib
import secrets
import shlex
import tarfile
import tempfile
from pathlib import Path
from urllib.parse import urlparse

from nas_access import NAS_DATA_ROOT, NAS_SERVER_ROOT, SYNOLOGY_DOCKER, SshCredential, copy_to_nas, run_remote

REPOSITORY_ROOT = Path(__file__).resolve().parents[2]
SERVER_SOURCE_DIRECTORY = REPOSITORY_ROOT / "server" / "field_feedback"
LOCAL_TOKEN_FILE = Path.home() / ".projectops" / "field_feedback_token"
LOCAL_URL_FILE = Path.home() / ".projectops" / "field_feedback_url"
# 서버 이미지에 넣지 않는 것 (시험·캐시)
EXCLUDED_SOURCE_NAMES = {"tests", "__pycache__", ".pytest_cache", ".venv", ".gitignore"}
TOKEN_BYTES = 32
# 코드 묶음 올리는 자리 (배포 계정이 쓸 수 있는 임시 폴더, 교체 단계가 풀고 지움)
UPLOADED_ARCHIVE_PATH = "/tmp/ballpen_field_feedback_src.tar.gz"


def _write_private_file(path: Path, content: str) -> None:
    """600 권한 파일 기록 (만들 때부터 600)"""
    path.parent.mkdir(parents=True, exist_ok=True)
    path.touch(mode=0o600, exist_ok=True)
    path.chmod(0o600)
    path.write_text(content, encoding="utf-8")


def read_server_base_url() -> str:
    if not LOCAL_URL_FILE.is_file():
        raise SystemExit(f"server url file missing: {LOCAL_URL_FILE}")
    return LOCAL_URL_FILE.read_text(encoding="utf-8").strip().rstrip("/")


def _build_source_archive(archive_path: Path) -> None:
    def exclude_filter(member: tarfile.TarInfo) -> tarfile.TarInfo | None:
        return None if set(Path(member.name).parts) & EXCLUDED_SOURCE_NAMES else member

    with tarfile.open(archive_path, "w:gz") as archive:
        archive.add(SERVER_SOURCE_DIRECTORY, arcname="src", filter=exclude_filter)


def deploy_server(credential: SshCredential) -> str:
    """폴더 준비(sudo) > 코드 업로드(임시 폴더) > 코드 교체·.env 호스트(sudo) > compose 빌드·기동 > 컨테이너 상태
    폴더 준비·교체를 sudo 로: 기존 config·src 소유자가 배포 계정과 달라 chmod·rm 이 막힘 (#230)"""
    host_name = urlparse(read_server_base_url()).hostname or ""
    server_root, data_root = shlex.quote(NAS_SERVER_ROOT), shlex.quote(NAS_DATA_ROOT)
    uploaded_archive = shlex.quote(UPLOADED_ARCHIVE_PATH)
    run_remote(
        credential, f"mkdir -p {server_root}/config {data_root} && chmod 700 {server_root}/config", is_sudo_used=True
    )
    with tempfile.TemporaryDirectory() as temporary_directory:
        archive_path = Path(temporary_directory) / "field_feedback_src.tar.gz"
        _build_source_archive(archive_path)
        copy_to_nas(credential, archive_path, UPLOADED_ARCHIVE_PATH)
    # 코드 교체 (config·데이터는 건드리지 않음), compose 파일은 src 사본을 루트로 복사, 올린 묶음은 성공·실패 공통 삭제
    run_remote(
        credential,
        f"cd {server_root} && rm -rf src && tar -xzf {uploaded_archive}; status=$?; rm -f {uploaded_archive}; "
        f"[ $status -eq 0 ] && cp src/docker-compose.yml docker-compose.yml "
        f"&& printf 'FIELD_FEEDBACK_HOST=%s\\n' {shlex.quote(host_name)} > .env && chmod 600 .env",
        is_sudo_used=True,
    )
    run_remote(credential, f"cd {server_root} && {SYNOLOGY_DOCKER} compose up -d --build", is_sudo_used=True)
    return run_remote(
        credential, f"{SYNOLOGY_DOCKER} ps --filter name=ballpen-field-feedback --format '{{{{.Names}}}} {{{{.Status}}}}'", is_sudo_used=True
    ).strip()


def rotate_app_token(credential: SshCredential, is_kept_previous: bool) -> None:
    """새 앱 토큰 발급 > NAS app_tokens 에 sha256 기록(이전 토큰 유지 선택) > 로컬 600 파일 저장 (값 출력 없음)"""
    new_token = secrets.token_urlsafe(TOKEN_BYTES)
    hashed_line = f"sha256:{hashlib.sha256(new_token.encode()).hexdigest()}"
    tokens_path = shlex.quote(f"{NAS_SERVER_ROOT}/config/app_tokens")
    redirect = ">>" if is_kept_previous else ">"
    run_remote(
        credential,
        f"mkdir -p {shlex.quote(NAS_SERVER_ROOT + '/config')} && umask 077 && echo {shlex.quote(hashed_line)} {redirect} {tokens_path} && chmod 600 {tokens_path}",
    )
    _write_private_file(LOCAL_TOKEN_FILE, f"{new_token}\n")
