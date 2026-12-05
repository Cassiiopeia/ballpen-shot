"""비교표 시험: 앱 debug.json 키 이름 여러 형태 <-> PC 재분석 결과"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from reanalysis import build_comparison_table  # noqa: E402


def test_comparison_matches_impacts_within_tolerance():
    app_debug = {"stageMilliseconds": {"model": 5000}, "totalMs": 5100,
                 "result": {"confirmedShots": [{"impactMicros": 1_000_000}, {"impact_ms": 3000}], "possibleShots": []}}
    pc_result = {"stageMilliseconds": {"model": 4800, "info": 70}, "totalMs": 4900,
                 "confirmedShots": [{"impactMs": 1020.0}, {"impactMs": 3010.0}], "possibleShots": [{"impactMs": 5000.0}]}
    table = build_comparison_table(app_debug, pc_result)
    assert "| model | 5000.0 | 4800.0 |" in table
    assert "| info | - | 70.0 |" in table
    assert "| 확정 | 1000, 3000 | 1020, 3010 | 같음 |" in table
    assert "| 후보 | - | 5000 | 0/1 |" in table


def test_comparison_reports_mismatch_count():
    table = build_comparison_table({"confirmedShots": [{"impactMs": 100}]}, {"confirmedShots": [{"impactMs": 900}]})
    assert "| 확정 | 100 | 900 | 0/1 |" in table
