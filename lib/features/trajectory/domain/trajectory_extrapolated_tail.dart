import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_original_tail.dart';

/// 물리 외삽 꼬리 (#249): 이 시각 뒤 점은 원근 비행 맞춤으로 이은 정점·하강·착지 (관측 아님)
/// 정확도 지표에서 제외, 착지까지 닿았으면 끝에 착지 표시 (편집에서 착지를 옮기거나 예측을 지울 수 있음)
@immutable
class TrajectoryExtrapolatedTail {
  const TrajectoryExtrapolatedTail({
    required this.start,
    required this.isLandingReached,
    this.isLandingMoved = false,
    this.isPredictionRemoved = false,
    this.isAppended = false,
    this.isAppendedAfterRemoval = false,
    this.seenLine = const <Offset>[],
    this.seenRatio = 1,
    this.original,
  });

  // JSON 키 (외삽 시작 시각 마이크로초, 착지 도달, 사용자가 옮긴 착지, 사용자가 지운 예측)
  static const String _startKey = 'extrapolatedFromMicroseconds';
  static const String _isLandingReachedKey = 'isLandingReached';
  static const String _isLandingMovedKey = 'isLandingMoved';

  static const String _isPredictionRemovedKey = 'isPredictionRemoved';

  static const String _isAppendedKey = 'isAppended';
  static const String _isAppendedAfterRemovalKey = 'isAppendedAfterRemoval';

  static const String _seenLineKey = 'seenLine';
  static const String _seenRatioKey = 'seenRatio';
  static const String _originalKey = 'originalTail';

  // 관측 선 중 그리는 비율 (0..1): 착지가 관측 끝에서 닿을 수 없는 자리면 그 앞에서 예측 구간 시작 (선 데이터는 그대로)
  final double seenRatio;

  // 착지를 처음 고칠 때 화면에 보이던 관측 구간 선: 길이 균등 간격의 저장 좌표 (빈 목록 = 점으로 계산)
  // 꼬리를 고쳐도 다시 계산하지 않음 (#555)
  final List<Offset> seenLine;

  // 착지를 옮기기 전의 처음 선 (null = 이 선이 처음 선, 키 없는 이전 저장본 포함)
  final TrajectoryOriginalTail? original;

  // 마지막 관측 점 시각 (이 시각 뒤 점이 외삽)
  final Duration start;

  // 꼬리가 지면 착지까지 닿음 (짧게 자른 꼬리는 false)
  final bool isLandingReached;

  // 편집에서 착지 손잡이를 끌어 꼬리를 휘거나 붙인 상태 (키 없는 이전 저장본은 false)
  final bool isLandingMoved;

  // 사용자가 예측 구간을 지움: 외삽 점 없음, 자동 예측 대상 아님 (#371, 키 없는 이전 저장본은 false)
  final bool isPredictionRemoved;

  // 처음 꼬리 없는 타구에 착지를 옮기며 덧붙인 꼬리: 다시 옮길 때 떼고 계산 (#648, 키 없는 이전 저장본은 false)
  final bool isAppended;

  // 예측을 지운 타구에 덧붙인 꼬리: 떼고 계산할 때 지움 표시를 되살림 (자동 예측이 다시 붙지 않게)
  final bool isAppendedAfterRemoval;

  bool isExtrapolated(Duration time) => !isPredictionRemoved && time > start;

  /// 편집에서 옮긴 착지 (사용자가 정한 끝이라 착지까지 닿은 꼬리로 봄)
  TrajectoryExtrapolatedTail withLandingMoved([
    List<Offset>? shownLine,
    double? shownRatio,
  ]) => TrajectoryExtrapolatedTail(
    start: start,
    isLandingReached: true,
    isLandingMoved: true,
    seenLine: shownLine ?? seenLine,
    seenRatio: shownRatio ?? seenRatio,
    original: original,
    isAppended: isAppended,
    isAppendedAfterRemoval: isAppendedAfterRemoval,
  );

  /// 처음 선을 함께 저장하는 꼬리
  TrajectoryExtrapolatedTail withOriginal(TrajectoryOriginalTail? kept) =>
      TrajectoryExtrapolatedTail(
        start: start,
        isLandingReached: isLandingReached,
        isLandingMoved: isLandingMoved,
        isPredictionRemoved: isPredictionRemoved,
        seenLine: seenLine,
        seenRatio: seenRatio,
        original: kept,
        isAppended: isAppended,
        isAppendedAfterRemoval: isAppendedAfterRemoval,
      );

  /// 점을 고친 타구: 저장한 관측 선과 처음 선을 버리고 점에서 다시 계산
  TrajectoryExtrapolatedTail withoutSeenLine() => TrajectoryExtrapolatedTail(
    start: start,
    isLandingReached: isLandingReached,
    isLandingMoved: isLandingMoved,
    isPredictionRemoved: isPredictionRemoved,
    isAppended: isAppended,
    isAppendedAfterRemoval: isAppendedAfterRemoval,
  );

  /// 관측 끝을 뒤로 옮긴 꼬리 (isSavedLineKept: 저장한 관측 선과 처음 선을 그대로 씀)
  TrajectoryExtrapolatedTail startingAt(
    Duration observedEnd, {
    bool isSavedLineKept = false,
  }) => TrajectoryExtrapolatedTail(
    start: observedEnd,
    isLandingReached: isLandingReached,
    isLandingMoved: isLandingMoved,
    isPredictionRemoved: isPredictionRemoved,
    isAppended: isAppended,
    isAppendedAfterRemoval: isAppendedAfterRemoval,
    seenLine: isSavedLineKept ? seenLine : const <Offset>[],
    seenRatio: isSavedLineKept ? seenRatio : 1,
    original: isSavedLineKept ? original : null,
  );

  /// 덧붙인 꼬리 표시
  TrajectoryExtrapolatedTail asAppended({required bool isAfterRemoval}) =>
      TrajectoryExtrapolatedTail(
        start: start,
        isLandingReached: isLandingReached,
        isLandingMoved: isLandingMoved,
        isPredictionRemoved: isPredictionRemoved,
        seenLine: seenLine,
        seenRatio: seenRatio,
        original: original,
        isAppended: true,
        isAppendedAfterRemoval: isAfterRemoval,
      );

  Map<String, Object?> toJson() => <String, Object?>{
    _startKey: start.inMicroseconds,
    if (isLandingReached) _isLandingReachedKey: true,
    if (isLandingMoved) _isLandingMovedKey: true,
    if (isPredictionRemoved) _isPredictionRemovedKey: true,
    if (isAppended) _isAppendedKey: true,
    if (isAppendedAfterRemoval) _isAppendedAfterRemovalKey: true,
    if (seenLine.isNotEmpty)
      _seenLineKey: <Object?>[
        for (final Offset position in seenLine)
          <double>[position.dx, position.dy],
      ],
    if (seenRatio < 1) _seenRatioKey: seenRatio,
    if (original case final TrajectoryOriginalTail kept)
      _originalKey: kept.toJson(),
  };

  /// JSON > 꼬리 (읽을 수 없으면 null)
  static TrajectoryExtrapolatedTail? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? startValue = json[_startKey];
    if (startValue is! num || !startValue.isFinite) return null;
    return TrajectoryExtrapolatedTail(
      start: Duration(microseconds: startValue.round()),
      isLandingReached: json[_isLandingReachedKey] == true,
      isLandingMoved: json[_isLandingMovedKey] == true,
      isPredictionRemoved: json[_isPredictionRemovedKey] == true,
      isAppended: json[_isAppendedKey] == true,
      isAppendedAfterRemoval: json[_isAppendedAfterRemovalKey] == true,
      seenLine: _readSeenLine(json[_seenLineKey]),
      seenRatio: switch (json[_seenRatioKey]) {
        final num ratio when ratio >= 0 && ratio <= 1 => ratio.toDouble(),
        _ => 1,
      },
      original: TrajectoryOriginalTail.fromJson(json[_originalKey]),
    );
  }

  /// [[x, y], ...] > 관측 선 (읽을 수 없는 값이 있으면 빈 목록)
  static List<Offset> _readSeenLine(Object? json) {
    if (json is! List) return const <Offset>[];
    final List<Offset> positions = <Offset>[];
    for (final Object? value in json) {
      if (value is! List || value.length != 2) return const <Offset>[];
      final Object? horizontal = value.first;
      final Object? vertical = value.last;
      if (horizontal is! num ||
          vertical is! num ||
          !horizontal.isFinite ||
          !vertical.isFinite) {
        return const <Offset>[];
      }
      positions.add(Offset(horizontal.toDouble(), vertical.toDouble()));
    }
    return List<Offset>.unmodifiable(positions);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrajectoryExtrapolatedTail &&
          other.start == start &&
          other.isLandingReached == isLandingReached &&
          other.isLandingMoved == isLandingMoved &&
          other.isPredictionRemoved == isPredictionRemoved &&
          other.isAppended == isAppended &&
          other.isAppendedAfterRemoval == isAppendedAfterRemoval &&
          other.seenRatio == seenRatio &&
          other.original == original &&
          listEquals(other.seenLine, seenLine);

  @override
  int get hashCode => Object.hash(
    start,
    isLandingReached,
    isLandingMoved,
    isPredictionRemoved,
    isAppended,
    isAppendedAfterRemoval,
    seenRatio,
    Object.hashAll(seenLine),
    original,
  );
}
