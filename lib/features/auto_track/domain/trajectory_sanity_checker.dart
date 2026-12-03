import 'dart:math' as math;

import 'impact_candidate.dart';

/// 건전성 검사 결과: 최종 점, 보정한 점 수, 발견한 이상 목록, 보정 전후 값, 강등 사유
class TrajectorySanityReport {
  const TrajectorySanityReport({
    required this.points,
    required this.correctedPointCount,
    required this.issueDescriptions,
    required this.correctionNotes,
    this.demotionReason,
  });

  /// 이상이 없을 때: 점은 그대로
  const TrajectorySanityReport.unchanged(this.points)
    : correctedPointCount = 0,
      issueDescriptions = const <String>[],
      correctionNotes = const <String>[],
      demotionReason = null;

  // 보정 뒤 최종 점 (강등이면 빈 목록)
  final List<TimedScreenPoint> points;
  // 물리 모델 점으로 바꾸거나 뺀 관측 점 수
  final int correctedPointCount;
  // 첫 검사에서 발견한 이상 (사유 문구)
  final List<String> issueDescriptions;
  // 보정 전후 값 (점별 한 줄)
  final List<String> correctionNotes;
  // 보정으로도 안 풀려 확정 대신 후보로 내리는 사유 (정상이면 null)
  final String? demotionReason;

  /// 검사 범위 뒤의 점(화면 밖 하강 구간)을 그대로 이어 붙인 보고서 (보정으로 끝난 시각보다 뒤인 점만)
  TrajectorySanityReport withTailPoints(List<TimedScreenPoint> tailPoints) {
    final double lastSeconds = points.isEmpty
        ? double.negativeInfinity
        : points.last.timeSeconds;
    return TrajectorySanityReport(
      points: <TimedScreenPoint>[
        ...points,
        for (final TimedScreenPoint tailPoint in tailPoints)
          if (tailPoint.timeSeconds > lastSeconds) tailPoint,
      ],
      correctedPointCount: correctedPointCount,
      issueDescriptions: issueDescriptions,
      correctionNotes: correctionNotes,
      demotionReason: demotionReason,
    );
  }

  bool get isDemoted => demotionReason != null;
  bool get hasIssue => issueDescriptions.isNotEmpty;
}

/// 궤적 초안 건전성 검사: 시간 역행, 시작점-공 거리, 좌우 편차, 방향 꺾임, 속도 불연속
/// 이상 > 관측 점을 물리 모델 점으로 교체 > 다시 검사 > 그래도 이상이면 강등 (정상 궤적은 그대로)
abstract final class TrajectorySanityChecker {
  // 물리 모델 시작 위치와 실제 공 위치의 허용 거리 (공 지름 배수)
  static const double maximumStartGapDiameters = 4;
  // 공 위치에서 좌우로 벗어날 수 있는 최대 폭 (화면 너비 비율)
  static const double maximumLateralDeviationFraction = 0.4;
  // 방향 전환으로 세는 최소 이동 (공 지름 배수, 그 미만은 흔들림)
  static const double minimumReversalDiameters = 1.5;
  // 방향 전환 허용 횟수: 위아래 1회(정점), 좌우 0회
  static const int maximumVerticalReversalCount = 1;
  static const int maximumHorizontalReversalCount = 0;
  // 관측 구간 이웃 속도 비 허용 범위 (뒤 / 앞): 멀어지며 느려지는 것은 정상
  static const double maximumSpeedUpRatio = 2.5;
  static const double minimumSlowDownRatio = 1 / 6;
  // 속도 비를 따질 최소 구간 길이 (공 지름 배수)
  static const double minimumSpeedSegmentDiameters = 1;

  /// observedCount: draft[1..observedCount]가 영상에서 잡힌 점, 그 뒤는 물리 모델 점
  /// physicsPointAt: 해당 시각의 물리 모델 화면 위치 (보이지 않거나 범위 밖이면 null)
  /// physicsStartPoint: 물리 모델이 가정한 시작 위치의 화면 위치
  static TrajectorySanityReport check({
    required List<TimedScreenPoint> draft,
    required int observedCount,
    required double ballDiameterPixels,
    required int frameWidth,
    required int frameHeight,
    required TimedScreenPoint? Function(double timeSeconds) physicsPointAt,
    required TimedScreenPoint? physicsStartPoint,
  }) {
    if (draft.length < 2 || ballDiameterPixels <= 0) {
      return TrajectorySanityReport.unchanged(draft);
    }
    final _Geometry geometry = _Geometry(
      ballDiameterPixels: ballDiameterPixels,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
    );
    final List<String> firstIssues = _findIssues(
      draft,
      observedCount,
      geometry,
      physicsStartPoint,
    );
    if (firstIssues.isEmpty) return TrajectorySanityReport.unchanged(draft);

    // 보정 (관측 점 > 같은 시각의 물리 모델 점, 없으면 제외)
    final List<TimedScreenPoint> corrected = <TimedScreenPoint>[draft.first];
    final List<String> notes = <String>[];
    int correctedCount = 0;
    int keptObservedCount = 0;
    for (int pointIndex = 1; pointIndex < draft.length; pointIndex++) {
      final TimedScreenPoint point = draft[pointIndex];
      final bool isObserved = pointIndex <= observedCount;
      if (point.timeSeconds <= corrected.last.timeSeconds) {
        notes.add(
          'dropped t=${_second(point.timeSeconds)} : time not increasing',
        );
        if (isObserved) correctedCount++;
        continue;
      }
      if (!isObserved) {
        corrected.add(point);
        continue;
      }
      correctedCount++;
      final TimedScreenPoint? physicsPoint = physicsPointAt(point.timeSeconds);
      if (physicsPoint == null) {
        notes.add('dropped t=${_second(point.timeSeconds)} : no physics point');
        continue;
      }
      notes.add(
        'replaced t=${_second(point.timeSeconds)} :'
        ' ${_position(point)} -> ${_position(physicsPoint)}',
      );
      corrected.add(physicsPoint);
      keptObservedCount++;
    }

    // 재검사 (남은 이상이 있거나 점이 모자라면 강등)
    final List<String> remainingIssues = corrected.length < 2
        ? <String>['too few points after correction']
        : _findIssues(
            corrected,
            keptObservedCount,
            geometry,
            physicsStartPoint,
          );
    return TrajectorySanityReport(
      points: remainingIssues.isEmpty ? corrected : const <TimedScreenPoint>[],
      correctedPointCount: correctedCount,
      issueDescriptions: firstIssues,
      correctionNotes: notes,
      demotionReason: remainingIssues.isEmpty ? null : remainingIssues.first,
    );
  }

  /// 이상 사유 목록 (없으면 빈 목록): 시간 역행 > 시작점-공 거리 > 좌우 편차 > 방향 꺾임 > 속도 불연속
  static List<String> _findIssues(
    List<TimedScreenPoint> points,
    int observedCount,
    _Geometry geometry,
    TimedScreenPoint? physicsStartPoint,
  ) {
    return <String>[
      ?_findTimeReversalIssue(points),
      ?_findStartGapIssue(points, geometry, physicsStartPoint),
      ?_findLateralDeviationIssue(points),
      ..._findReversalIssues(points, geometry),
      ?_findSpeedJumpIssue(points, observedCount, geometry),
    ];
  }

  /// 시간 역행: 앞 점보다 시각이 늦지 않은 첫 점
  static String? _findTimeReversalIssue(List<TimedScreenPoint> points) {
    for (int pointIndex = 1; pointIndex < points.length; pointIndex++) {
      if (points[pointIndex].timeSeconds <=
          points[pointIndex - 1].timeSeconds) {
        return 'time reversed at point $pointIndex';
      }
    }
    return null;
  }

  /// 시작점-공 거리 (물리 모델 시작 위치 <-> 실제 공 위치)
  static String? _findStartGapIssue(
    List<TimedScreenPoint> points,
    _Geometry geometry,
    TimedScreenPoint? physicsStartPoint,
  ) {
    if (physicsStartPoint == null) return null;
    final double gap = geometry.distanceDiameters(
      points.first,
      physicsStartPoint,
    );
    if (gap <= maximumStartGapDiameters) return null;
    return 'start far from ball : ${gap.toStringAsFixed(1)} diameters'
        ' (max ${maximumStartGapDiameters.toStringAsFixed(0)})';
  }

  /// 좌우 편차 (공 위치 기준)
  static String? _findLateralDeviationIssue(List<TimedScreenPoint> points) {
    double maximumDeviation = 0;
    for (final TimedScreenPoint point in points) {
      maximumDeviation = math.max(
        maximumDeviation,
        (point.x - points.first.x).abs(),
      );
    }
    if (maximumDeviation <= maximumLateralDeviationFraction) return null;
    return 'lateral deviation : ${maximumDeviation.toStringAsFixed(2)} of width'
        ' (max ${maximumLateralDeviationFraction.toStringAsFixed(2)})';
  }

  /// 방향 꺾임 (좌우 전환, 위아래 정점 외 추가 전환)
  static List<String> _findReversalIssues(
    List<TimedScreenPoint> points,
    _Geometry geometry,
  ) {
    final int horizontalReversals = _countReversals(
      points,
      geometry,
      isHorizontal: true,
    );
    final int verticalReversals = _countReversals(
      points,
      geometry,
      isHorizontal: false,
    );
    return <String>[
      if (horizontalReversals > maximumHorizontalReversalCount)
        'horizontal direction reversed $horizontalReversals times',
      if (verticalReversals > maximumVerticalReversalCount)
        'vertical direction reversed $verticalReversals times',
    ];
  }

  /// 속도 불연속 (관측 구간의 이웃 구간 속도 비, 첫 위반만)
  static String? _findSpeedJumpIssue(
    List<TimedScreenPoint> points,
    int observedCount,
    _Geometry geometry,
  ) {
    final int lastSpeedPoint = math.min(observedCount, points.length - 1);
    double? previousSpeed;
    for (int pointIndex = 1; pointIndex <= lastSpeedPoint; pointIndex++) {
      final double length = geometry.distanceDiameters(
        points[pointIndex - 1],
        points[pointIndex],
      );
      final double seconds =
          points[pointIndex].timeSeconds - points[pointIndex - 1].timeSeconds;
      if (seconds <= 0 || length < minimumSpeedSegmentDiameters) continue;
      final double speed = length / seconds;
      if (previousSpeed != null) {
        final double ratio = speed / previousSpeed;
        if (ratio > maximumSpeedUpRatio || ratio < minimumSlowDownRatio) {
          return 'speed jump at point $pointIndex : x${ratio.toStringAsFixed(2)}';
        }
      }
      previousSpeed = speed;
    }
    return null;
  }

  /// 이동 방향 전환 횟수 (공 지름 배수 이상 움직인 구간만, 흔들림 제외)
  static int _countReversals(
    List<TimedScreenPoint> points,
    _Geometry geometry, {
    required bool isHorizontal,
  }) {
    int reversalCount = 0;
    double previousSign = 0;
    for (int pointIndex = 1; pointIndex < points.length; pointIndex++) {
      final double delta = isHorizontal
          ? geometry.horizontalDiameters(
              points[pointIndex - 1],
              points[pointIndex],
            )
          : geometry.verticalDiameters(
              points[pointIndex - 1],
              points[pointIndex],
            );
      if (delta.abs() < minimumReversalDiameters) continue;
      final double sign = delta.sign;
      if (previousSign != 0 && sign != previousSign) reversalCount++;
      previousSign = sign;
    }
    return reversalCount;
  }

  static String _second(double timeSeconds) =>
      '${timeSeconds.toStringAsFixed(3)}s';

  static String _position(TimedScreenPoint point) =>
      '(${point.x.toStringAsFixed(3)},${point.y.toStringAsFixed(3)})';
}

/// 정규화 좌표 차이 > 공 지름 배수 (화면 픽셀 비율 반영)
class _Geometry {
  const _Geometry({
    required this.ballDiameterPixels,
    required this.frameWidth,
    required this.frameHeight,
  });

  final double ballDiameterPixels;
  final int frameWidth;
  final int frameHeight;

  double horizontalDiameters(TimedScreenPoint from, TimedScreenPoint to) =>
      (to.x - from.x) * frameWidth / ballDiameterPixels;

  double verticalDiameters(TimedScreenPoint from, TimedScreenPoint to) =>
      (to.y - from.y) * frameHeight / ballDiameterPixels;

  double distanceDiameters(TimedScreenPoint from, TimedScreenPoint to) {
    final double horizontal = horizontalDiameters(from, to);
    final double vertical = verticalDiameters(from, to);
    return math.sqrt(horizontal * horizontal + vertical * vertical);
  }
}
