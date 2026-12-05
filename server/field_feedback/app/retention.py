"""보관 기간 정리: 날짜 폴더(YYYYMMDD) 이름 기준 보관 일수 지난 폴더 통째 삭제
날짜 형식이 아닌 폴더·파일은 건드리지 않음"""
from __future__ import annotations

import logging
import shutil
import threading
from collections.abc import Callable
from datetime import date, datetime, timedelta
from pathlib import Path

from app.session_storage import DAY_FOLDER_PATTERN

logger = logging.getLogger("field_feedback.retention")


def purge_expired_day_folders(data_root: Path, today: date, retention_days: int) -> list[str]:
    """보관 기한(오늘 - 보관 일수)보다 이전 날짜 폴더 삭제 > 지운 폴더 이름 목록"""
    if not data_root.is_dir():
        return []
    oldest_kept_day = today - timedelta(days=retention_days)
    removed_folder_names: list[str] = []
    for day_directory in sorted(data_root.iterdir()):
        if not day_directory.is_dir() or not DAY_FOLDER_PATTERN.fullmatch(day_directory.name):
            continue
        try:
            folder_day = datetime.strptime(day_directory.name, "%Y%m%d").date()
        except ValueError:
            continue
        if folder_day < oldest_kept_day:
            shutil.rmtree(day_directory)
            removed_folder_names.append(day_directory.name)
    return removed_folder_names


def start_retention_thread(
    data_root: Path,
    retention_days: int,
    interval_seconds: int,
    today_provider: Callable[[], date] = date.today,
) -> threading.Event:
    """정리 반복 스레드 시작 (시작 즉시 1회, 이후 주기마다) > 멈춤 신호 반환"""
    stop_signal = threading.Event()

    def run_retention_loop() -> None:
        while not stop_signal.is_set():
            try:
                removed = purge_expired_day_folders(data_root, today_provider(), retention_days)
                if removed:
                    logger.info("[retention] removed day folders: %s", ",".join(removed))
            except OSError as error:
                logger.warning("[retention] failed : %s", type(error).__name__)
            stop_signal.wait(interval_seconds)

    threading.Thread(target=run_retention_loop, name="retention", daemon=True).start()
    return stop_signal
