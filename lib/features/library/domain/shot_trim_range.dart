import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 영상 자르기 구간: 남길 시작·끝 시각 (원본 영상 기준, 샷에 저장되는 값이며 없으면 전체)
/// 경계 보정은 모두 여기서: 영상 안으로 제한, 최소 길이 보장, 전체와 같으면 null
@immutable
class ShotTrimRange {
  const ShotTrimRange._({required this.start, required this.end});

  /// 남길 최소 길이 (손잡이가 겹치지 않게)
  static const Duration minimumDuration = Duration(seconds: 1);

  /// 제안 구간: 타구 임팩트 앞·착지 뒤에 남길 여유
  static const Duration suggestionMargin = Duration(seconds: 2);

  // 저장된 자동 구간을 타구의 것으로 보는 오차
  static const Duration _matchTolerance = Duration(milliseconds: 200);

  // JSON 키 (마이크로초 정수)
  static const String _startKey = 'trimStartMicroseconds';
  static const String _endKey = 'trimEndMicroseconds';

  final Duration start;
  final Duration end;

  Duration get duration => end - start;

  /// 영상 길이 기준 남는 비율 0..1 (예상 파일 크기 계산용)
  double toKeptFraction(Duration videoDuration) =>
      videoDuration <= Duration.zero
      ? 1
      : duration.inMicroseconds / videoDuration.inMicroseconds;

  /// 영상을 자를 수 있는지 (최소 길이보다 짧으면 자르기 없음)
  static bool canTrim(Duration videoDuration) =>
      videoDuration >= minimumDuration;

  /// 시작·끝 > 구간 (영상 안으로 제한, 최소 길이 미만이면 끝을 밀어 맞춤, 전체와 같거나 자를 수 없으면 null)
  static ShotTrimRange? clamped({
    required Duration start,
    required Duration end,
    required Duration videoDuration,
  }) {
    if (!canTrim(videoDuration)) return null;
    final Duration clampedStart = _clamp(
      start,
      Duration.zero,
      videoDuration - minimumDuration,
    );
    final Duration clampedEnd = _clamp(
      end,
      clampedStart + minimumDuration,
      videoDuration,
    );
    if (clampedStart == Duration.zero && clampedEnd == videoDuration) {
      return null;
    }
    return ShotTrimRange._(start: clampedStart, end: clampedEnd);
  }

  /// 손잡이 하나를 옮긴 구간 (반대쪽 끝은 최소 길이를 남기고 멈춤)
  static ShotTrimRange? withDraggedEdge(
    ShotTrimRange? current, {
    required bool isStartDragged,
    required Duration time,
    required Duration videoDuration,
  }) {
    final Duration currentStart = current?.start ?? Duration.zero;
    final Duration currentEnd = current?.end ?? videoDuration;
    return clamped(
      start: isStartDragged
          ? _min(time, currentEnd - minimumDuration)
          : currentStart,
      end: isStartDragged
          ? currentEnd
          : _max(time, currentStart + minimumDuration),
      videoDuration: videoDuration,
    );
  }

  /// 고른 타구(없으면 첫 타구) > 제안 구간: 임팩트 suggestionMargin 전 ~ 착지 suggestionMargin 후
  /// 타구가 없거나 줄어드는 길이가 최소 길이 미만이면 null (제안하지 않음)
  static ShotTrimRange? suggestedFor(
    List<BallFlight> flights, {
    required Duration videoDuration,
    int? selectedFlightIndex,
  }) {
    final BallFlight? selected =
        selectedFlightIndex != null && selectedFlightIndex < flights.length
        ? flights[selectedFlightIndex]
        : null;
    final List<(Duration, Duration)> selectedSpans = flightSpansOf(<BallFlight>[
      ?selected,
    ]);
    final List<(Duration, Duration)> spans = selectedSpans.isEmpty
        ? flightSpansOf(flights)
        : selectedSpans;
    if (spans.isEmpty) return null;
    final ShotTrimRange? suggestion = clamped(
      start: spans.first.$1 - suggestionMargin,
      end: spans.first.$2 + suggestionMargin,
      videoDuration: videoDuration,
    );
    if (suggestion == null ||
        videoDuration - suggestion.duration < minimumDuration) {
      return null;
    }
    return suggestion;
  }

  /// 지금 타구에 맞는 자동 구간 (null: 정할 수 없음)
  /// 고른 타구가 있으면 그 타구 기준, 없으면 current가 어느 타구의 자동 구간일 때 유지, 아니면 첫 타구 기준
  static ShotTrimRange? resolvedAutoFor(
    ShotTrimRange? current,
    List<BallFlight> flights, {
    required Duration videoDuration,
    int? selectedFlightIndex,
  }) {
    final bool hasSelectedSpan =
        selectedFlightIndex != null &&
        selectedFlightIndex < flights.length &&
        flightSpansOf(<BallFlight>[flights[selectedFlightIndex]]).isNotEmpty;
    final bool isStillValid =
        current != null &&
        !hasSelectedSpan &&
        flights.any(
          (BallFlight flight) => current._isCloseTo(
            suggestedFor(<BallFlight>[flight], videoDuration: videoDuration),
          ),
        );
    if (isStillValid) return current;
    return suggestedFor(
      flights,
      videoDuration: videoDuration,
      selectedFlightIndex: selectedFlightIndex,
    );
  }

  /// 양 끝 차이가 허용 오차 안 (플레이어와 영상 정보의 길이 차이 흡수)
  bool _isCloseTo(ShotTrimRange? other) =>
      other != null &&
      (start - other.start).abs() <= _matchTolerance &&
      (end - other.end).abs() <= _matchTolerance;

  /// 구간 밖으로 일부가 잘리는 타구 수 (임팩트 시각 또는 마지막 점이 구간 밖)
  int countCutFlights(List<BallFlight> flights) => <(Duration, Duration)>[
    for (final (Duration, Duration) span in flightSpansOf(flights))
      if (span.$1 < start || span.$2 > end) span,
  ].length;

  /// 타구마다 (시작 = 임팩트 시각, 끝 = 마지막 점 시각), 점이 없는 타구는 제외
  static List<(Duration, Duration)> flightSpansOf(List<BallFlight> flights) =>
      <(Duration, Duration)>[
        for (final BallFlight flight in flights)
          if (flight.points.isNotEmpty && flight.markerTime != null)
            (flight.markerTime!, flight.points.last.time),
      ];

  Map<String, Object?> toJson() => <String, Object?>{
    _startKey: start.inMicroseconds,
    _endKey: end.inMicroseconds,
  };

  /// JSON > 구간 (값이 없거나 읽을 수 없거나 최소 길이 미만이면 null = 전체)
  static ShotTrimRange? fromJson(Object? json) {
    if (json is! Map<Object?, Object?>) return null;
    final Object? startValue = json[_startKey];
    final Object? endValue = json[_endKey];
    if (startValue is! num || endValue is! num) return null;
    final Duration start = Duration(microseconds: startValue.round());
    final Duration end = Duration(microseconds: endValue.round());
    if (start < Duration.zero || end - start < minimumDuration) return null;
    return ShotTrimRange._(start: start, end: end);
  }

  @override
  bool operator ==(Object other) =>
      other is ShotTrimRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  static Duration _min(Duration first, Duration second) =>
      first <= second ? first : second;

  static Duration _max(Duration first, Duration second) =>
      first >= second ? first : second;

  static Duration _clamp(Duration value, Duration low, Duration high) =>
      _min(_max(value, low), high);
}
