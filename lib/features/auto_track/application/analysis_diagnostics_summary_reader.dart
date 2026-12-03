import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/logging/diagnostic_summary_log.dart';
import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';

/// 후보 한 건의 판단값 (진단 요약 문자열 그대로, 값이 없으면 null)
@immutable
class AnalysisCandidateDiagnostics {
  const AnalysisCandidateDiagnostics({
    this.timeLabel,
    this.kindName,
    this.shapeName,
    this.confidenceLabel,
    this.clickScoreLabel,
    this.sanityLabel,
    this.decision,
    this.restObjectLabel,
  });

  // "3.50s"
  final String? timeLabel;
  // ImpactCandidateKind 이름: ballLaunch, ballMoved
  final String? kindName;
  // ShotShape 이름: highFlight, lowLiner, ground, none
  final String? shapeName;
  // "0.82"
  final String? confidenceLabel;
  // 타구음 점수 "0.71"
  final String? clickScoreLabel;
  // 건전성(방향 포함): none, ok, corrected:N demotion:사유 issues:[...]
  final String? sanityLabel;
  // 판정: confirmed, possible, demoted to possible (사유), dropped (...)
  // 요약 한 줄 길이 제한(300자)에 잘리면 null
  final String? decision;
  // 정지 물체 판정과 단서 값: "ball contrast=95 ..."
  final String? restObjectLabel;

  AnalysisCandidateDiagnostics withRestObject(String label) =>
      AnalysisCandidateDiagnostics(
        timeLabel: timeLabel,
        kindName: kindName,
        shapeName: shapeName,
        confidenceLabel: confidenceLabel,
        clickScoreLabel: clickScoreLabel,
        sanityLabel: sanityLabel,
        decision: decision,
        restObjectLabel: label,
      );
}

/// 분석 한 건의 판단값: 소리 줄, 결과 줄, 후보 목록
@immutable
class AnalysisDiagnosticsSnapshot {
  const AnalysisDiagnosticsSnapshot({
    required this.soundLine,
    required this.resultLine,
    required this.candidates,
  });

  // "sound : transients=4" 형태
  final String? soundLine;
  // "result : success confirmed=1 possible=2" 형태
  final String? resultLine;
  final List<AnalysisCandidateDiagnostics> candidates;
}

/// 진단 요약(DiagnosticSummaryLog) > 판단값 읽기
/// 형식 원본은 AnalysisDiagnosticsRecorder (의견 보내기 진단과 같은 원본)
abstract final class AnalysisDiagnosticsSummaryReader {
  // 요약 줄 머리글: 첫 줄 "analysis {파일 이름}", 후보·정지 물체(후보 다음 줄)·소리·결과 줄
  static const String _analysisHeaderPrefix = 'analysis ';
  static const String _candidateLinePrefix = 'candidate : ';
  static const String _restObjectLinePrefix = 'rest object : ';
  static const String _soundLinePrefix = 'sound : ';
  static const String _resultLinePrefix = 'result : ';
  // 후보 줄 구분: "... sanity=값 > 판정"
  static const String _sanityMarker = ' sanity=';
  static const String _decisionSeparator = ' > ';
  static const String _keyValueSeparator = '=';

  /// 이 영상의 가장 최근 분석 판단값, 기록이 없으면 null
  static AnalysisDiagnosticsSnapshot? findLatestFor(String videoPath) {
    final String header =
        '$_analysisHeaderPrefix'
        '${LogValueSanitizer.sanitizeKeepingUnicode(LogValueSanitizer.fileNameOf(videoPath))}';
    final List<String> summaries = DiagnosticSummaryLog.recentSummaries();
    for (final String summary in summaries.reversed) {
      final List<String> lines = summary.split('\n');
      if (lines.first == header) return parse(lines);
    }
    return null;
  }

  /// 요약 한 건의 줄 목록 > 판단값
  static AnalysisDiagnosticsSnapshot parse(List<String> summaryLines) {
    String? soundLine;
    String? resultLine;
    final List<AnalysisCandidateDiagnostics> candidates =
        <AnalysisCandidateDiagnostics>[];
    for (final String line in summaryLines) {
      if (line.startsWith(_soundLinePrefix)) soundLine = line;
      if (line.startsWith(_resultLinePrefix)) resultLine = line;
      if (line.startsWith(_restObjectLinePrefix) && candidates.isNotEmpty) {
        candidates.last = candidates.last.withRestObject(
          line.substring(_restObjectLinePrefix.length),
        );
      }
      if (line.startsWith(_candidateLinePrefix)) {
        candidates.add(
          parseCandidateLine(line.substring(_candidateLinePrefix.length)),
        );
      }
    }
    return AnalysisDiagnosticsSnapshot(
      soundLine: soundLine,
      resultLine: resultLine,
      candidates: List<AnalysisCandidateDiagnostics>.unmodifiable(candidates),
    );
  }

  /// 후보 줄 본문 "t=3.50s kind=... sanity=ok > confirmed" > 판단값
  @visibleForTesting
  static AnalysisCandidateDiagnostics parseCandidateLine(String candidateBody) {
    final int sanityStart = candidateBody.indexOf(_sanityMarker);
    final String scoreText = sanityStart < 0
        ? candidateBody
        : candidateBody.substring(0, sanityStart);
    final Map<String, String> scoreByKey = _readKeyValues(scoreText);
    String? sanityLabel;
    String? decision;
    if (sanityStart >= 0) {
      final String sanityAndDecision = candidateBody.substring(
        sanityStart + _sanityMarker.length,
      );
      final int decisionStart = sanityAndDecision.indexOf(_decisionSeparator);
      sanityLabel = decisionStart < 0
          ? sanityAndDecision
          : sanityAndDecision.substring(0, decisionStart);
      decision = decisionStart < 0
          ? null
          : sanityAndDecision.substring(
              decisionStart + _decisionSeparator.length,
            );
    }
    return AnalysisCandidateDiagnostics(
      timeLabel: scoreByKey['t'],
      kindName: scoreByKey['kind'],
      shapeName: scoreByKey['shape'],
      confidenceLabel: scoreByKey['confidence'],
      clickScoreLabel: scoreByKey['click'],
      sanityLabel: sanityLabel,
      decision: decision,
    );
  }

  /// "a=1 b=2" > {a: 1, b: 2}
  static Map<String, String> _readKeyValues(String text) {
    final Map<String, String> valueByKey = <String, String>{};
    for (final String token in text.split(' ')) {
      final int separatorIndex = token.indexOf(_keyValueSeparator);
      if (separatorIndex <= 0) continue;
      valueByKey[token.substring(0, separatorIndex)] = token.substring(
        separatorIndex + 1,
      );
    }
    return valueByKey;
  }
}
