import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 영상 자르기 구간: 남길 시작·끝 시각 (원본 영상 기준, 샷에 저장되는 값이며 없으면 전체)
/// 경계 보정은 모두 여기서: 영상 안으로 제한, 최소 길이 보장, 전체와 같으면 null
@immutable
class ShotTrimRange {
  const ShotTrimRange._({
    required this.start,
    required this.end,
    this.coversAllFlights = false,
  });

  /// 남길 최소 길이 (손잡이가 겹치지 않게)
  static const Duration minimumDuration = Duration(seconds: 1);

  /// 제안 구간: 타구 임팩트 앞·착지 뒤에 남길 여유
  static const Duration suggestionMargin = Duration(seconds: 2);

  // JSON 키 (마이크로초 정수)
  static const String _startKey = 'trimStartMicroseconds';
  static const String _endKey = 'trimEndMicroseconds';
  static const String _coversAllFlightsKey = 'coversAllFlights';

  final Duration start;
  final Duration end;

  /// 모든 타구를 담는 자동 구간 (타구가 바뀌면 다시 전체 타구로 계산, 선택한 타구로 좁히지 않음)
  final bool coversAllFlights;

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
    return _around(spans.first, videoDuration);
  }

  /// 모든 타구 > 제안 구간: 첫 임팩트 suggestionMargin 전 ~ 마지막 착지 suggestionMargin 후 (사이는 남김)
  /// 분석 뒤 자동 적용과 타구를 고르지 않은 가위가 씀
  static ShotTrimRange? suggestedForAll(
    List<BallFlight> flights, {
    required Duration videoDuration,
  }) {
    final List<(Duration, Duration)> spans = flightSpansOf(flights);
    if (spans.isEmpty) return null;
    final ShotTrimRange? suggestion = _around((
      spans.map(((Duration, Duration) span) => span.$1).reduce(_min),
      spans.map(((Duration, Duration) span) => span.$2).reduce(_max),
    ), videoDuration);
    return suggestion == null
        ? null
        : ShotTrimRange._(
            start: suggestion.start,
            end: suggestion.end,
            coversAllFlights: true,
          );
  }

  /// 타구 구간 앞뒤에 여유 (줄어드는 길이가 최소 길이 미만이면 null)
  static ShotTrimRange? _around(
    (Duration, Duration) span,
    Duration videoDuration,
  ) {
    final ShotTrimRange? range = clamped(
      start: span.$1 - suggestionMargin,
      end: span.$2 + suggestionMargin,
      videoDuration: videoDuration,
    );
    if (range == null || videoDuration - range.duration < minimumDuration) {
      return null;
    }
    return range;
  }

  /// 지금 타구에 맞는 자동 구간 (null: 자르지 않음)
  /// 전체 타구 구간이면 전체 타구에서, 아니면 고른 타구 > current의 타구 > 둘 다 없으면 전체 (다른 타구로 추측하지 않음)
  static ShotTrimRange? resolvedAutoFor(
    ShotTrimRange? current,
    List<BallFlight> flights, {
    required Duration videoDuration,
    int? selectedFlightIndex,
  }) {
    if (current != null && current.coversAllFlights) {
      return suggestedForAll(flights, videoDuration: videoDuration);
    }
    final bool hasSelectedSpan =
        selectedFlightIndex != null &&
        selectedFlightIndex < flights.length &&
        flightSpansOf(<BallFlight>[flights[selectedFlightIndex]]).isNotEmpty;
    final BallFlight? target = hasSelectedSpan
        ? flights[selectedFlightIndex]
        : current?._findOwner(flights, videoDuration);
    return target == null
        ? null
        : suggestedFor(<BallFlight>[target], videoDuration: videoDuration);
  }

  /// 이 구간의 타구: 선이 걸친 타구 중 자동 구간이 같은 것 > 가장 길게 겹치는 것 (같으면 앞)
  BallFlight? _findOwner(List<BallFlight> flights, Duration videoDuration) {
    BallFlight? owner;
    Duration longestOverlap = Duration.zero;
    for (final BallFlight flight in flights) {
      final bool isInRange = flightSpansOf(<BallFlight>[
        flight,
      ]).any(((Duration, Duration) span) => span.$1 < end && span.$2 > start);
      if (!isInRange) continue;
      final ShotTrimRange? range = suggestedFor(<BallFlight>[
        flight,
      ], videoDuration: videoDuration);
      if (range == this) return flight;
      final Duration overlap = range == null
          ? Duration.zero
          : _min(end, range.end) - _max(start, range.start);
      if (owner == null || overlap > longestOverlap) {
        owner = flight;
        longestOverlap = overlap;
      }
    }
    return owner;
  }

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
    if (coversAllFlights) _coversAllFlightsKey: true,
  };

  /// JSON > 구간 (값이 없거나 읽을 수 없거나 최소 길이 미만이면 null = 전체)
  static ShotTrimRange? fromJson(Object? json) {
    if (json is! Map<Object?, Object?>) return null;
    final Object? startValue = json[_startKey];
    final Object? endValue = json[_endKey];
    if (startValue is! num || endValue is! num) return null;
    // 넘치는 수(1e999)는 Infinity 로 읽혀 round 가 던짐
    if (!startValue.isFinite || !endValue.isFinite) return null;
    final Duration start = Duration(microseconds: startValue.round());
    final Duration end = Duration(microseconds: endValue.round());
    if (start < Duration.zero || end - start < minimumDuration) return null;
    return ShotTrimRange._(
      start: start,
      end: end,
      coversAllFlights: json[_coversAllFlightsKey] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ShotTrimRange &&
      other.start == start &&
      other.end == end &&
      other.coversAllFlights == coversAllFlights;

  @override
  int get hashCode => Object.hash(start, end, coversAllFlights);

  static Duration _min(Duration first, Duration second) =>
      first <= second ? first : second;

  static Duration _max(Duration first, Duration second) =>
      first >= second ? first : second;

  static Duration _clamp(Duration value, Duration low, Duration high) =>
      _min(_max(value, low), high);
}
