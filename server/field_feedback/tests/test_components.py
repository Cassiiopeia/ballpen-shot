"""부품 시험: 30일 보관 정리(가짜 날짜), 접속 IP 판정, 이슈 토큰 파일, 이슈 본문"""
from __future__ import annotations

from datetime import date

from app.issue_body import build_issue_body, build_issue_title, read_outcome
from app.retention import purge_expired_day_folders


def test_retention_removes_only_day_folders_older_than_30_days(tmp_path):
    for name in ("20261104", "20261105", "20261106", "20261205", "notes", "2026110"):
        (tmp_path / name).mkdir()
        (tmp_path / name / "file").write_text("x")
    (tmp_path / "20261101.txt").write_text("keep")
    removed = purge_expired_day_folders(tmp_path, today=date(2026, 12, 5), retention_days=30)
    # 기한 = 11/05: 그 이전(11/04)만 삭제, 날짜 형식 아닌 것은 유지
    assert removed == ["20261104"]
    assert sorted(path.name for path in tmp_path.iterdir()) == ["2026110", "20261101.txt", "20261105", "20261106", "20261205", "notes"]


def test_issue_body_summarizes_without_mentions_or_paths_outside_session():
    session = {"sessionId": "0123456789abcdef", "createdAt": "2026-12-05T15:30:12+09:00", "mode": "fast",
               "device": {"model": "SM-S918N", "os": "Android", "osVersion": "16"}, "app": {"version": "0.34.0", "commit": "06906a5"},
               "video_meta": {"width": 1920, "height": 1080, "fps": 60, "durationMs": 8200}}
    note = {"memo": "착지 틀림 @team", "points": [{"timeMs": 65300, "memo": "임팩트 | 늦음"}]}
    events = [{"type": "stage_start", "stage": "sound", "t": 0}, {"type": "stage_end", "stage": "sound", "t": 1500},
              {"type": "stall", "stage": "ballModel", "unit": "chunk 3"}, {"type": "fail"}]
    body = build_issue_body(session, note, {"error": {"message": "timeout"}}, events, "20261205/153012_SM-S918N_0123456789abcdef")
    assert "@​team" in body and "@team" not in body
    assert "| 1:05.30 | 임팩트 / 늦음 |" in body
    assert "| sound | 1.5초 |" in body
    assert "있음 1회" in body and "결말: fail" in body and "timeout" in body
    assert "field-feedback/20261205/153012_SM-S918N_0123456789abcdef" in body
    title = build_issue_title(session, note)
    assert title.startswith("[현장피드백] 2026-12-05 15:30 SM-S918N fast 착지 틀림")
    assert read_outcome({}, []) == "unknown"
