#!/usr/bin/env python3
"""App Store Connect 진단 읽기 전용 수집: 빌드별 진단 서명(hang, 메모리, 디스크, 실행), 성능 지표, TestFlight 크래시 제보 집계.

개인정보 제외: 제보 본문·이메일·크래시 로그 원문은 가져오지 않고 기종·OS·빌드·건수만 집계.
결과: 표준 출력 요약 + OUTPUT_DIR 아래 JSON (워크플로 아티팩트)
"""
import json
import os
import sys
import urllib.error
import urllib.request
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import asc_client  # noqa: E402

RECENT_BUILD_COUNT = 15  # 최근 업로드 순 빌드 수
METRICS_ACCEPT = "application/vnd.apple.xcode-metrics+json"


def _get(url: str, token: str, accept: str | None = None) -> dict | None:
    """GET 1회. 지원 안 되는 빌드·권한 없음은 None (사유는 stderr)."""
    headers = {"Authorization": f"Bearer {token}", "User-Agent": "projectops-asc-client"}
    if accept:
        headers["Accept"] = accept
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=60) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        print(f"  [skip] HTTP {e.code} {url.split('?')[0].replace(asc_client.BASE_URL, '')}", file=sys.stderr)
    except (urllib.error.URLError, OSError, ValueError) as e:
        print(f"  [skip] {type(e).__name__} {url.split('?')[0]}", file=sys.stderr)
    return None


def _collect_build(build: dict, token: str, out_dir: Path) -> dict:
    build_id = build["id"]
    version = (build.get("attributes") or {}).get("version")
    row = {"build": version, "signatures": [], "has_metrics": False}
    sig_page = _get(asc_client._url(f"/v1/builds/{build_id}/diagnosticSignatures", {"limit": 200}), token)
    for sig in (sig_page or {}).get("data") or []:
        attrs = sig.get("attributes") or {}
        logs = _get(asc_client._url(f"/v1/diagnosticSignatures/{sig['id']}/logs", {"limit": 200}), token)
        device_models = Counter()
        os_versions = Counter()
        for log in (logs or {}).get("data") or []:
            meta = (log.get("attributes") or {}).get("diagnosticMetaData") or {}
            device_models[meta.get("deviceType", "?")] += 1
            os_versions[meta.get("osVersion", "?")] += 1
        row["signatures"].append({
            "type": attrs.get("diagnosticType"), "signature": attrs.get("signature"),
            "weight": attrs.get("weight"), "insight": attrs.get("insight"),
            "log_devices": dict(device_models), "log_os": dict(os_versions)})
    metrics = _get(asc_client._url(f"/v1/builds/{build_id}/perfPowerMetrics", {}), token, METRICS_ACCEPT)
    if metrics:
        row["has_metrics"] = True
        (out_dir / f"perfPowerMetrics_build{version}.json").write_text(json.dumps(metrics))
    return row


def _collect_crash_feedback(app_id: str, token: str) -> dict:
    """TestFlight 크래시 제보 집계 (본문·이메일 제외)"""
    by_build, by_device, by_os = Counter(), Counter(), Counter()
    total = 0
    url = asc_client._url(f"/v1/apps/{app_id}/betaFeedbackCrashSubmissions", {"limit": 200})
    while url:
        page = _get(url, token)
        if page is None:
            break
        for item in page.get("data") or []:
            attrs = item.get("attributes") or {}
            total += 1
            by_build[str(attrs.get("buildBundleId") or "?")] += 1
            by_device[str(attrs.get("deviceModel") or "?")] += 1
            by_os[str(attrs.get("osVersion") or "?")] += 1
        url = (page.get("links") or {}).get("next")
    return {"total": total, "by_build": dict(by_build), "by_device": dict(by_device), "by_os": dict(by_os)}


def main() -> int:
    token = asc_client.token_from_env()
    app_id = os.environ.get("ASC_APP_ID", "").strip()
    if not token or not app_id:
        print("missing ASC token or ASC_APP_ID", file=sys.stderr)
        return 1
    out_dir = Path(os.environ.get("OUTPUT_DIR", "asc-diagnostics"))
    out_dir.mkdir(parents=True, exist_ok=True)
    builds_page = _get(asc_client._url("/v1/builds", {
        "filter[app]": app_id, "limit": RECENT_BUILD_COUNT, "sort": "-uploadedDate"}), token) or {}
    rows = [_collect_build(build, token, out_dir) for build in builds_page.get("data") or []]
    result = {"builds": rows, "crash_feedback": _collect_crash_feedback(app_id, token)}
    (out_dir / "summary.json").write_text(json.dumps(result, indent=1))
    print(json.dumps(result, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
