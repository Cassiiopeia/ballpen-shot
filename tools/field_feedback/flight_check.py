"""선이 실제 공을 따라가는지: 수작업 정답(fixtures/flight_gt) <-> 분석 결과를 프레임별로 비교
정답: flight_points.csv (원본), corrections/label_overrides.csv (의심 라벨의 영상별 대체, 원본은 그대로)
기준 목록(flight_follow_baseline.txt)의 영상이 하나라도 공을 놓치거나 따라간 수가 하한 아래면 실패 (#668)"""
from __future__ import annotations

import csv
import json
import math
import statistics
import subprocess
from collections import defaultdict
from pathlib import Path

BASELINE_LIST = Path(__file__).resolve().parent / "flight_follow_baseline.txt"
GROUND_TRUTH_DIRECTORY = "flight_gt"
OVERRIDE_FILE = "corrections/label_overrides.csv"
# 정답·앱 좌표 공통: 세운 원본 화면 (px)
FRAME_WIDTH, FRAME_HEIGHT = 1080, 1920
# 맞은 점 거리 상한: 짧은 변의 3% (오차가 8px 이하와 128px 이상으로 갈려 그 사이는 결과 같음)
MATCH_DISTANCE_PIXELS = 0.03 * FRAME_WIDTH
# 공을 따라감: 맞은 점 비율 하한, 판정에 필요한 최소 점 수
FOLLOW_RATIO, MINIMUM_JUDGED_POINTS = 0.8, 2
MINIMUM_FOLLOWED_VIDEOS = 26
# 정답 타구로 볼 임팩트 시각 차 (초)
IMPACT_TOLERANCE_SECONDS = 0.3
# 정답 보간: 같은 프레임으로 볼 시각 차, 앞뒤 정답 사이 최대 간격 (초)
SAME_FRAME_SECONDS, MAXIMUM_GAP_SECONDS = 0.017, 0.11

Points = dict[int, tuple[float, float]]


def read_truth(fixtures: Path, is_override_applied: bool) -> dict[str, Points]:
    """영상 > {프레임: 보이는 공 좌표}, 대체 라벨이 있는 영상은 그 영상 전체를 바꿈"""
    directory = fixtures / GROUND_TRUTH_DIRECTORY
    truth = _read_points(directory / "flight_points.csv")
    override_path = directory / OVERRIDE_FILE
    if is_override_applied and override_path.is_file():
        truth.update(_read_points(override_path))
    return truth


def _read_points(path: Path) -> dict[str, Points]:
    points: dict[str, Points] = defaultdict(dict)
    with path.open(encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            if row["visible"] == "1" and row["x"]:
                points[row["file"]][int(row["frame"])] = (float(row["x"]), float(row["y"]))
    return dict(points)


def read_impact_frames(fixtures: Path) -> dict[str, int]:
    with (fixtures / GROUND_TRUTH_DIRECTORY / "summary.csv").open(encoding="utf-8") as stream:
        return {row["file"]: int(row["impact_frame"]) for row in csv.DictReader(stream)}


def read_frame_times(video_path: Path) -> dict[int, float]:
    """프레임 번호(round(pts × fps)) > 표시 시각 (가변 프레임 대응)"""
    output = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=avg_frame_rate:packet=pts_time",
         "-of", "json", str(video_path)],
        capture_output=True, check=True, text=True,
    ).stdout
    probe = json.loads(output)
    numerator, denominator = probe["streams"][0]["avg_frame_rate"].split("/")
    frames_per_second = int(numerator) / int(denominator)
    times = (float(packet["pts_time"]) for packet in probe["packets"] if "pts_time" in packet)
    return {round(time * frames_per_second): time for time in times}


def _parse_line(text: str) -> list[tuple[float, float, float]]:
    """'시각ms:x,y …' (화면 비율) > (초, px, px)"""
    line = []
    for item in text.split():
        time, position = item.split(":")
        horizontal, vertical = position.split(",")
        line.append((float(time) / 1000, float(horizontal) * FRAME_WIDTH, float(vertical) * FRAME_HEIGHT))
    return line


def _position_at(line: list[tuple[float, float, float]], time: float) -> tuple[float, float] | None:
    """시각순 점 목록 > 그 시각 위치 (앞뒤 간격이 크면 None)"""
    if not line:
        return None
    nearest = min(line, key=lambda point: abs(point[0] - time))
    if abs(nearest[0] - time) <= SAME_FRAME_SECONDS:
        return nearest[1], nearest[2]
    for before, after in zip(line, line[1:]):
        if before[0] <= time <= after[0] and after[0] - before[0] <= MAXIMUM_GAP_SECONDS:
            ratio = (time - before[0]) / (after[0] - before[0])
            return before[1] + (after[1] - before[1]) * ratio, before[2] + (after[2] - before[2]) * ratio
    return None


def judge_video(shots: list[dict], points: Points, times: dict[int, float], impact_frame: int) -> dict:
    """영상 1개 판정: 정답 임팩트의 타구 > 추적 점 맞음 비율, 그린 선의 정답 거리"""
    impact = times.get(impact_frame)
    near = [shot for shot in shots if impact is not None and abs(shot["impactMs"] / 1000 - impact) <= IMPACT_TOLERANCE_SECONDS]
    if not near:
        return {"verdict": "못 찾음", "line": []}
    shot = min(near, key=lambda candidate: abs(candidate["impactMs"] / 1000 - impact))
    truth_line = [(times[frame], *points[frame]) for frame in sorted(points) if frame in times]
    errors = [math.dist((x, y), truth) for time, x, y in _parse_line(shot["launch"])
              if (truth := _position_at(truth_line, time))]
    drawn = _parse_line(shot["drawn"])
    line = [math.dist(position, (x, y)) for time, x, y in truth_line if (position := _position_at(drawn, time))]
    if len(errors) < MINIMUM_JUDGED_POINTS:
        return {"verdict": "판정 불가", "line": line}
    followed = sum(error <= MATCH_DISTANCE_PIXELS for error in errors) / len(errors) >= FOLLOW_RATIO
    return {"verdict": "공을 따라감" if followed else "다른 것을 따라감", "line": line}


def summarize_flight(label: str, judged: dict[str, dict]) -> str:
    followed = [result for result in judged.values() if result["verdict"] == "공을 따라감"]
    off_line = sum(any(error > MATCH_DISTANCE_PIXELS for error in result["line"]) for result in followed)
    return (f"flight_gt({label}): 공 따라감 {len(followed)}/{len(judged)}, 다른 것 {len(judged) - len(followed)}, "
            f"선-정답 {MATCH_DISTANCE_PIXELS:.0f}px 초과 구간 있는 영상 {off_line}")


def check_flights(results: list[dict], fixtures: Path, locate_video, output_path: Path) -> tuple[str, bool]:
    """분석 결과(영상별 타구) > 원본·대체 라벨 요약 줄, 통과 여부. 영상별 값은 output_path 에 저장"""
    shots_by_file = {result["file"]: result["shots"] for result in results if result["group"] == "known_shot"}
    impact_frames = read_impact_frames(fixtures)
    lines, report = [], {}
    for label, is_override_applied in (("원본 라벨", False), ("수정 라벨", True)):
        judged = {}
        for file_name, points in sorted(read_truth(fixtures, is_override_applied).items()):
            times = read_frame_times(locate_video(file_name))
            judged[file_name] = judge_video(shots_by_file.get(file_name, []), points, times, impact_frames[file_name])
        lines.append(summarize_flight(label, judged))
        report[label] = {
            file_name: {"verdict": result["verdict"],
                        "lineMedian": round(statistics.median(result["line"])) if result["line"] else None,
                        "lineMaximum": round(max(result["line"])) if result["line"] else None}
            for file_name, result in judged.items()
        }
    output_path.write_text(json.dumps(report, ensure_ascii=False, indent=1), encoding="utf-8")
    # 판정은 수정 라벨 기준 (마지막 반복)
    followed = {name for name, result in report["수정 라벨"].items() if result["verdict"] == "공을 따라감"}
    lost = sorted(set(BASELINE_LIST.read_text(encoding="utf-8").split()) - followed)
    lines += [f"flight_gt lost {name}: {report['수정 라벨'].get(name, {}).get('verdict', '정답 없음')}" for name in lost]
    is_passed = not lost and len(followed) >= MINIMUM_FOLLOWED_VIDEOS
    lines.append(f"flight_gt: {'PASS' if is_passed else 'FAIL'}")
    return "\n".join(lines), is_passed
