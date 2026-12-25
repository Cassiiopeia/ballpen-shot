import 'package:flutter/foundation.dart';

/// 분석할 영상 구간 (원본 영상 기준, 없으면 전체). 분석·보관함·대기열이 함께 쓰는 값 (#738)
@immutable
class AnalysisRange {
  const AnalysisRange({required this.start, required this.end});

  // JSON 키 (마이크로초 정수)
  static const String _startKey = 'startMicroseconds';
  static const String _endKey = 'endMicroseconds';

  final Duration start;
  final Duration end;

  Duration get duration => end - start;

  Map<String, Object?> toJson() => <String, Object?>{
    _startKey: start.inMicroseconds,
    _endKey: end.inMicroseconds,
  };

  /// JSON > 구간 (읽을 수 없거나 끝이 시작보다 뒤가 아니면 null = 전체)
  static AnalysisRange? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? startValue = json[_startKey];
    final Object? endValue = json[_endKey];
    if (startValue is! num || endValue is! num) return null;
    // 넘치는 수(1e999)는 Infinity 로 읽혀 round 가 던짐
    if (!startValue.isFinite || !endValue.isFinite) return null;
    if (startValue < 0 || endValue <= startValue) return null;
    return AnalysisRange(
      start: Duration(microseconds: startValue.round()),
      end: Duration(microseconds: endValue.round()),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AnalysisRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}
