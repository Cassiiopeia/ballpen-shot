"""NAS 접속: projectops 저장 자격(기본 synology-chan4760) > ssh 명령·scp 받기/보내기
주소·계정·비밀번호는 저장 자격에서 메모리로만 읽음 (출력·파일 기록 없음, sshpass 는 환경변수로 전달)"""
from __future__ import annotations

import json
import os
import shlex
import subprocess
from dataclasses import dataclass
from pathlib import Path

PROJECTOPS_CLI = Path.home() / ".projectops" / "bin" / "projectops_cli.py"
# 저장 자격 이름·NAS 프로젝트 폴더 (환경변수로 바꿀 수 있음)
NAS_CREDENTIAL_NAME = os.environ.get("FIELD_FEEDBACK_NAS_CRED", "synology-chan4760")
NAS_PROJECT_ROOT = os.environ.get("FIELD_FEEDBACK_NAS_ROOT", "/volume1/projects/ballpen-shot")
NAS_DATA_ROOT = f"{NAS_PROJECT_ROOT}/field-feedback"
NAS_SERVER_ROOT = f"{NAS_PROJECT_ROOT}/field-feedback-server"
SYNOLOGY_DOCKER = "/var/packages/ContainerManager/target/usr/bin/docker"
SSH_OPTIONS = ["-o", "StrictHostKeyChecking=accept-new", "-o", "ConnectTimeout=15", "-o", "ServerAliveInterval=30"]


class NasAccessError(Exception):
    pass


@dataclass(frozen=True)
class SshCredential:
    host: str
    port: int
    user: str
    password: str

    def __repr__(self) -> str:
        # 디버그 출력에도 비밀값 미포함
        return f"SshCredential(user={self.user}, port={self.port})"


def load_ssh_credential(credential_name: str = NAS_CREDENTIAL_NAME) -> SshCredential:
    """projectops 저장 자격 > SshCredential (값 출력 없음)"""
    completed = subprocess.run(
        ["python3", str(PROJECTOPS_CLI), "launch", "cred", "show", "--name", credential_name, "--reveal"],
        capture_output=True, text=True, env={**os.environ, "PYTHONIOENCODING": "utf-8"}, check=False,
    )
    try:
        parsed = json.loads(completed.stdout)
    except json.JSONDecodeError:
        raise NasAccessError(f"credential {credential_name} unreadable (exit {completed.returncode})") from None
    record = parsed.get("credential", parsed)
    if not all(record.get(key) for key in ("host", "user", "password")):
        raise NasAccessError(f"credential {credential_name} needs host, user, password")
    return SshCredential(str(record["host"]), int(record.get("port") or 22), str(record["user"]), str(record["password"]))


def _masked_error(credential: SshCredential, stderr: str) -> str:
    """오류 문구에서 주소 가림"""
    return stderr.strip()[-400:].replace(credential.host, "<nas>")


def _sshpass_environment(credential: SshCredential) -> dict[str, str]:
    return {**os.environ, "SSHPASS": credential.password}


def run_remote(credential: SshCredential, command: str, is_sudo_used: bool = False, is_failure_raised: bool = True) -> str:
    """원격 명령 실행 > stdout (sudo 는 비밀번호를 표준 입력으로 전달)"""
    remote_command = f"sudo -S -p '' sh -c {shlex.quote(command)}" if is_sudo_used else command
    completed = subprocess.run(
        ["sshpass", "-e", "ssh", *SSH_OPTIONS, "-p", str(credential.port), f"{credential.user}@{credential.host}", remote_command],
        input=f"{credential.password}\n" if is_sudo_used else None,
        capture_output=True, text=True, env=_sshpass_environment(credential), check=False,
    )
    if is_failure_raised and completed.returncode != 0:
        raise NasAccessError(f"remote exit {completed.returncode}: {_masked_error(credential, completed.stderr)}")
    return completed.stdout


def stream_remote(credential: SshCredential, command: str) -> subprocess.Popen:
    """원격 명령 출력을 줄 단위로 따라 읽기용 프로세스"""
    return subprocess.Popen(
        ["sshpass", "-e", "ssh", *SSH_OPTIONS, "-p", str(credential.port), f"{credential.user}@{credential.host}", command],
        stdout=subprocess.PIPE, text=True, env=_sshpass_environment(credential),
    )


def copy_from_nas(credential: SshCredential, remote_paths: list[str], local_directory: Path) -> None:
    """NAS 파일 여러 개 > 로컬 폴더 (scp, 시놀로지는 SFTP 대신 원래 scp 방식 사용)"""
    local_directory.mkdir(parents=True, exist_ok=True)
    # 파일마다 1회 (여러 원격 파일을 한 번에 받으면 시놀로지 scp 가 비밀번호를 다시 물어 실패)
    for path in remote_paths:
        _run_scp(credential, [f"{credential.user}@{credential.host}:{shlex.quote(path)}", str(local_directory)])


def copy_to_nas(credential: SshCredential, local_path: Path, remote_path: str) -> None:
    _run_scp(credential, [str(local_path), f"{credential.user}@{credential.host}:{shlex.quote(remote_path)}"])


def _run_scp(credential: SshCredential, arguments: list[str]) -> None:
    completed = subprocess.run(
        ["sshpass", "-e", "scp", "-O", *SSH_OPTIONS, "-P", str(credential.port), *arguments],
        capture_output=True, text=True, env=_sshpass_environment(credential), check=False,
    )
    if completed.returncode != 0:
        raise NasAccessError(f"scp exit {completed.returncode}: {_masked_error(credential, completed.stderr)}")
