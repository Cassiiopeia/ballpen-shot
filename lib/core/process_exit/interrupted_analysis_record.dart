import 'dart:convert';

/// 끊긴 분석 기록 1건: 알아챈 시각, 직전 종료 사유, 마지막 진행 한 줄, 그때의 MetricKit 종료 횟수(증가분 기준)
/// 영상 파일 이름·경로는 담지 않음
class InterruptedAnalysisRecord {
  const InterruptedAnalysisRecord({
    required this.recordedAtText,
    required this.exitReasonName,
    required this.progressLine,
    this.exitTotalsAtLaunch = const <String, int>{},
  });

  final String recordedAtText;
  final String exitReasonName;
  final String progressLine;
  // iOS 만: 끊김을 알아챈 실행이 새 지표를 받기 전의 누적 횟수
  final Map<String, int> exitTotalsAtLaunch;

  // MetricKit 누적 지표 안에서 받은 묶음 수 키 (ios ProcessExitChannel.swift accumulate 와 같아야 함)
  static const String payloadCountKey = 'payloadCount';

  String encode() => jsonEncode(<String, Object?>{
    'recordedAt': recordedAtText,
    'exitReason': exitReasonName,
    'progressLine': progressLine,
    'exitTotalsAtLaunch': exitTotalsAtLaunch,
  });

  /// 저장 글 > 기록 (없거나 형식이 다르면 null)
  static InterruptedAnalysisRecord? decode(String? encodedRecord) {
    if (encodedRecord == null) return null;
    try {
      final Object? decoded = jsonDecode(encodedRecord);
      if (decoded is! Map) return null;
      final Object? recordedAt = decoded['recordedAt'];
      final Object? exitReason = decoded['exitReason'];
      final Object? progressLine = decoded['progressLine'];
      if (recordedAt is! String ||
          exitReason is! String ||
          progressLine is! String) {
        return null;
      }
      return InterruptedAnalysisRecord(
        recordedAtText: recordedAt,
        exitReasonName: exitReason,
        progressLine: progressLine,
        exitTotalsAtLaunch: readTotals(decoded['exitTotalsAtLaunch']),
      );
    } on FormatException {
      return null;
    }
  }

  /// 채널·저장 값 > 종류별 횟수 (숫자가 아닌 항목은 뺌)
  static Map<String, int> readTotals(Object? totals) => <String, int>{
    if (totals is Map)
      for (final MapEntry<Object?, Object?> entry in totals.entries)
        if (entry.value case final int count) '${entry.key}': count,
  };

  /// 진단 글: 끊긴 분석 + (iOS) 종류별 종료 횟수와 끊김 뒤 증가분
  /// MetricKit 은 하루 단위로 늦게 옴 > 새 묶음이 없으면 not received yet
  String toReportText(Map<String, int> currentTotals) {
    final StringBuffer text = StringBuffer()
      ..writeln('[last interrupted analysis]')
      ..writeln('noticed: $recordedAtText exit: $exitReasonName')
      ..writeln('last state: $progressLine');
    final bool hasNewPayload =
        (currentTotals[payloadCountKey] ?? 0) >
        (exitTotalsAtLaunch[payloadCountKey] ?? 0);
    text.writeln(
      '[app exit counts : ${hasNewPayload ? 'updated since then' : 'not received yet for this exit'}]',
    );
    for (final MapEntry<String, int> entry in currentTotals.entries) {
      if (entry.key == payloadCountKey || entry.value == 0) continue;
      final int increase = entry.value - (exitTotalsAtLaunch[entry.key] ?? 0);
      text.writeln(
        '${entry.key}: ${entry.value}${increase > 0 ? ' (+$increase)' : ''}',
      );
    }
    return text.toString().trimRight();
  }
}
