from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import detection_check  # noqa: E402


def test_summary_counts_shots_by_group_and_truth() -> None:
    results = [
        {"file": "a.mov", "group": "known_shot", "impact_frame": "300", "shots": [{"impactMs": 10033}]},
        {"file": "b.mov", "group": "known_shot", "impact_frame": "300", "shots": [{"impactMs": 2000}]},
        {"file": "c.mov", "group": "no_shot", "impact_frame": "", "shots": []},
    ]
    assert detection_check.summarize(results, None).splitlines() == [
        "known_shot: clips=2 shots=2 truthFound=1",
        "no_shot: clips=1 shots=0",
        "pre_swing: clips=0 shots=0",
    ]
