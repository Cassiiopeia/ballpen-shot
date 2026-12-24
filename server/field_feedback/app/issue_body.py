"""현장 피드백 이슈 제목·본문 만들기 (표준 라이브러리만: 서버·에이전트 도구 공통 단일 원본)
입력: session.json, note.json, debug.json, events.ndjson 줄 목록 > (제목, 본문)
영상·프레임·IP·토큰은 넣지 않음 (공개 레포)"""
from __future__ import annotations

from typing import Any

MEMO_TITLE_EXCERPT_LENGTH = 30
ERROR_TEXT_MAX_LENGTH = 600
TABLE_CELL_MAX_LENGTH = 200
TERMINAL_EVENT_TYPES = ("finish", "fail", "cancel")


def pick_value(mapping: Any, *keys: str) -> Any:
    """여러 키 이름(camelCase·snake_case) 중 처음 있는 값"""
    if not isinstance(mapping, dict):
        return None
    for key in keys:
        if mapping.get(key) not in (None, ""):
            return mapping[key]
    return None


def _neutralize_text(text: Any, max_length: int = TABLE_CELL_MAX_LENGTH) -> str:
    """사용자 글 > 표·멘션 안전 문자열 (줄바꿈·| 정리, @ 뒤 폭 없는 공백)"""
    cleaned = " ".join(str(text).split()).replace("|", "/").replace("@", "@​")
    return cleaned if len(cleaned) <= max_length else f"{cleaned[:max_length]}…"


def _neutralize_code_block(text: Any) -> str:
    """오류 글 > 코드 블록 안전 문자열 (블록을 닫는 ``` 와 @ 무력화, 줄바꿈 유지)"""
    return str(text)[:ERROR_TEXT_MAX_LENGTH].replace("```", "'''").replace("@", "@\u200b")


def _format_milliseconds(milliseconds: Any) -> str:
    try:
        value = float(milliseconds)
    except (TypeError, ValueError):
        return "-"
    return f"{value / 1000:.1f}초" if value >= 1000 else f"{value:.0f}ms"


def _format_time_point(milliseconds: Any) -> str:
    """재생 위치 ms > 0:09.26 (앱 시트·편집기 표기와 같은 1/100초)"""
    try:
        total_hundredths = int(float(milliseconds) // 10)
    except (TypeError, ValueError):
        return "-"
    minutes, hundredths = divmod(total_hundredths, 6000)
    return f"{minutes}:{hundredths / 100:05.2f}"


def read_stage_milliseconds(debug: dict[str, Any], events: list[dict[str, Any]]) -> dict[str, float]:
    """단계별 시간: debug.json(stageMilliseconds·stages) 우선 > 이벤트 stage_start·stage_end 짝"""
    for container in (debug, debug.get("analysis"), debug.get("timeline")):
        stage_map = pick_value(container, "stageMilliseconds", "stage_milliseconds", "stages")
        if isinstance(stage_map, dict) and stage_map:
            return {str(name): float(value) for name, value in stage_map.items() if isinstance(value, (int, float))}
    started_at: dict[str, float] = {}
    durations: dict[str, float] = {}
    for event in events:
        stage = pick_value(event, "stage")
        moment = pick_value(event, "t", "elapsedMs", "elapsed_ms")
        if stage is None or not isinstance(moment, (int, float)):
            continue
        if event.get("type") == "stage_start":
            started_at[str(stage)] = float(moment)
        elif event.get("type") == "stage_end" and str(stage) in started_at:
            durations[str(stage)] = float(moment) - started_at.pop(str(stage))
    return durations


def read_stall_events(debug: dict[str, Any], events: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """멈춤: 이벤트 + debug.json stalls (앱은 같은 멈춤을 양쪽에 남김 > 시각 t 같으면 1건)"""
    stalls: list[dict[str, Any]] = []
    seen_moments: set[Any] = set()
    debug_stalls = pick_value(debug, "stalls")
    candidates = [event for event in events if event.get("type") == "stall"]
    if isinstance(debug_stalls, list):
        candidates.extend(stall for stall in debug_stalls if isinstance(stall, dict))
    for stall in candidates:
        moment = stall.get("t")
        if moment is not None and moment in seen_moments:
            continue
        seen_moments.add(moment)
        stalls.append(stall)
    return stalls


def _describe_stall_work(stall: dict[str, Any]) -> str:
    """멈춤 때 돌던 작업: unit·workUnit, 없으면 앱이 보낸 열린 단계 목록(openStages)"""
    work = pick_value(stall, "unit", "workUnit")
    if work is None and isinstance(stall.get("openStages"), list):
        work = ", ".join(str(stage) for stage in stall["openStages"]) or None
    return str(work) if work is not None else "-"


def read_outcome(debug: dict[str, Any], events: list[dict[str, Any]]) -> str:
    """분석 결말: 마지막 마감 이벤트(finish·fail·cancel) > debug outcome·status > 알 수 없음"""
    for event in reversed(events):
        if event.get("type") in TERMINAL_EVENT_TYPES:
            return str(event["type"])
    return str(pick_value(debug, "outcome", "status") or "unknown")


def _read_points(note: dict[str, Any]) -> list[dict[str, Any]]:
    points = pick_value(note, "points", "timePoints", "time_points", "markers")
    return [point for point in points if isinstance(point, dict)] if isinstance(points, list) else []


def _count_shots(debug: dict[str, Any], key_camel: str, key_snake: str) -> int | None:
    shots = pick_value(debug.get("result") if isinstance(debug.get("result"), dict) else {}, key_camel, key_snake)
    shots = shots if shots is not None else pick_value(debug, key_camel, key_snake)
    return len(shots) if isinstance(shots, list) else None


# 세션 종류 > 이슈 제목 머리 (모르는 종류·종류 없는 옛 세션은 의견 보내기)
ISSUE_TITLE_PREFIX_BY_KIND = {
    "manual": "[현장피드백]",
    "auto_crash": "[자동전송:비정상종료]",
    "auto_failure": "[자동전송:분석실패]",
}


def build_issue_title(session: dict[str, Any], note: dict[str, Any]) -> str:
    prefix = ISSUE_TITLE_PREFIX_BY_KIND.get(str(session.get("kind") or "manual"), ISSUE_TITLE_PREFIX_BY_KIND["manual"])
    created_at = str(session.get("createdAt", ""))[:16].replace("T", " ")
    device_model = _neutralize_text(pick_value(session.get("device"), "model", "deviceModel") or "unknown", 40)
    mode = _neutralize_text(session.get("mode") or "unknown", 20)
    memo = _neutralize_text(pick_value(note, "memo", "note", "message") or "", MEMO_TITLE_EXCERPT_LENGTH)
    return f"{prefix} {created_at} {device_model} {mode} {memo}".strip()


def build_issue_body(
    session: dict[str, Any],
    note: dict[str, Any],
    debug: dict[str, Any],
    events: list[dict[str, Any]],
    relative_session_path: str,
) -> str:
    """메모 > 시점 > 기기·앱·방식 > 영상 > 단계별 시간 > 멈춤·결말·결과 > NAS 경로·받는 법"""
    device = session.get("device") or {}
    app = session.get("app") or {}
    video = session.get("video_meta") or session.get("videoMeta") or {}
    memo = pick_value(note, "memo", "note", "message")
    lines = ["## 메모", "", f"> {_neutralize_text(memo, 2000)}" if memo else "(메모 없음)", ""]

    # 시점 목록
    points = _read_points(note)
    lines += ["## 시점", ""]
    if points:
        lines += ["| 시점 | 메모 |", "|---|---|"]
        for point in points:
            moment = pick_value(point, "timeMs", "time_ms", "positionMs", "t")
            lines.append(f"| {_format_time_point(moment)} | {_neutralize_text(pick_value(point, 'memo', 'note', 'text') or '')} |")
    else:
        lines.append("(시점 없음)")

    # 기기·앱·방식·영상
    lines += ["", "## 기기, 앱, 방식", "", "| 항목 | 값 |", "|---|---|"]
    rows = [
        ("기기", pick_value(device, "model", "deviceModel")),
        ("OS", " ".join(str(part) for part in (pick_value(device, "os"), pick_value(device, "osVersion", "os_version")) if part)),
        ("CPU 코어", pick_value(device, "cpuCores", "cpu_cores")),
        ("앱 버전", " ".join(str(part) for part in (pick_value(app, "version"), pick_value(app, "buildNumber", "build_number")) if part)),
        ("커밋", pick_value(app, "commit")),
        ("분석 방식", session.get("mode")),
        ("영상", _describe_video(video)),
    ]
    lines += [f"| {label} | {_neutralize_text(value)} |" for label, value in rows if value not in (None, "")]

    # 단계별 시간
    stage_milliseconds = read_stage_milliseconds(debug, events)
    lines += ["", "## 단계별 시간", ""]
    if stage_milliseconds:
        lines += ["| 단계 | 시간 |", "|---|---|"]
        lines += [f"| {_neutralize_text(name)} | {_format_milliseconds(value)} |" for name, value in stage_milliseconds.items()]
        total = pick_value(debug, "totalMs", "total_ms")
        if total is not None:
            lines.append(f"| 전체 | {_format_milliseconds(total)} |")
    else:
        lines.append("(단계 기록 없음)")

    # 멈춤·결말·결과·오류
    stalls = read_stall_events(debug, events)
    lines += ["", "## 진행 상태", "", f"- 결말: {read_outcome(debug, events)}"]
    lines.append(f"- 멈춤(30초 이상 진행 없음): {'있음 ' + str(len(stalls)) + '회' if stalls else '없음'}")
    for stall in stalls[:5]:
        lines.append(f"  - 단계 {_neutralize_text(pick_value(stall, 'stage', 'lastStage') or '-')}, 작업 {_neutralize_text(_describe_stall_work(stall))}")
    for label, camel, snake in (("확정 타구", "confirmedShots", "confirmed_shots"), ("후보 타구", "possibleShots", "possible_shots")):
        count = _count_shots(debug, camel, snake)
        if count is not None:
            lines.append(f"- {label}: {count}개")
    error = pick_value(debug, "error", "failure")
    if error:
        error_text = pick_value(error, "message", "reason") if isinstance(error, dict) else error
        lines += ["", "## 오류", "", "```", _neutralize_code_block(error_text), "```"]

    lines += [
        "", "## NAS 세션", "",
        f"- 경로: `field-feedback/{relative_session_path}`",
        f"- 받기: `python3 tools/field_feedback/field_feedback.py fetch {session.get('sessionId', '')}`",
        "- 영상과 프레임은 공개 레포라 이슈에 올리지 않음",
    ]
    return "\n".join(lines) + "\n"


def _describe_video(video: dict[str, Any]) -> str:
    if not isinstance(video, dict) or not video:
        return ""
    width, height = pick_value(video, "width"), pick_value(video, "height")
    parts = [
        f"{width}x{height}" if width and height else None,
        f"{pick_value(video, 'fps')}fps" if pick_value(video, "fps") else None,
        _format_milliseconds(pick_value(video, "durationMs", "duration_ms")) if pick_value(video, "durationMs", "duration_ms") else None,
        pick_value(video, "codec"),
        f"{float(pick_value(video, 'sizeBytes', 'size_bytes')) / 1048576:.1f}MB" if pick_value(video, "sizeBytes", "size_bytes") else None,
        f"회전 {pick_value(video, 'rotation')}" if pick_value(video, "rotation") not in (None, 0) else None,
    ]
    return ", ".join(str(part) for part in parts if part)
