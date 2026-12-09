import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_descent_deceleration.dart';

/// 끌어 고친 예측 꼬리 모양 (#371, 닫힌 식): 시간 비율(0 꼬리 시작, 1 착지) > 위치
/// 세로: 정점 기울기 0인 포물선 하나, 가로: 진행 비율의 2차식, 하강 구간은 원근 감속으로 후반이 느려짐 (#420)
/// 바늘 방지: 정점 둘레가 좁거나 시작 방향이 크게 꺾이면 정점을 낮춤, 고리(자기 교차)가 남으면 가로를 단조로, 착지가 오르는 선 바로 위면 착지에서 끝나는 상승
/// 내려가는 중에 시작: 정점 없이 점점 빨라지는 하강 (착지는 시작보다 아래로 제한)
class TrajectoryTailArc {
  const TrajectoryTailArc._({
    required this.start,
    required this.landing,
    required this.riseHeight,
    required double horizontalSlope,
    required double verticalSlope,
    required this.apexProgress,
  }) : _horizontalSlope = horizontalSlope,
       _verticalSlope = verticalSlope;

  // 정점이 시작·착지보다 위에 있는 최소 높이 (정규화 좌표)
  static const double minimumRiseHeight = 0.03;
  static const double minimumFallHeight = 0.03;
  // 손으로 고친 정점을 두는 위쪽 한계 (화면 세로 비율): 정점이 보여야 모양을 알고 끌 수 있음
  static const double _highestApexPosition = 0.06;
  // 바늘 판정: 정점에서 이 깊이 아래의 선 폭이 이보다 좁으면 바늘
  static const double _widthProbeDepth = 0.1;
  static const double _minimumApexWidth = 0.045;
  // 착지가 거의 같은 가로이거나 반대편일 때 시작 방향으로 벌릴 수 있는 가로 기울기 하한 (진행 1당)
  static const double _minimumTurnSlope = 0.65;
  // 시작에서 관측 방향과 어긋나도 되는 각 (라디안, 약 12도: 점을 지나는 선이 이 정도는 부드럽게 이음)
  static const double _maximumStartKinkRadians = 0.21;
  // 하강 시작 세로 속도 / 평균 세로 속도
  static const double _descentStartRatio = 0.5;
  // 고리 판정 표본 선분 수
  static const int _loopProbeSegmentCount = 40;
  // 정점 높이 이분 탐색 횟수
  static const int _searchRounds = 24;

  final Offset start;
  final Offset landing;
  // 시작에서 정점까지 높이 (0 = 내려가기만 함)
  final double riseHeight;
  final double _horizontalSlope;
  // 내려가기만 하는 꼬리의 시작 세로 기울기
  final double _verticalSlope;
  // 정점의 진행 비율 (내려가기만 하면 0)
  final double apexProgress;

  /// 오르던 꼬리: preferredRiseHeight(정점은 화면 안) 이하에서 바늘이 아닌 가장 높은 정점
  /// direction: 꼬리 시작의 진행 방향, through: 지나게 할 자리의 가로 위치 (꼬리 모양 점 끌기)
  factory TrajectoryTailArc.rising({
    required Offset start,
    required Offset direction,
    required Offset landing,
    required double preferredRiseHeight,
    double? throughHorizontal,
  }) {
    // 착지가 화면 위쪽이면 정점은 착지보다도 위
    final double lowest = math.max(
      minimumRiseHeight,
      start.dy - landing.dy + minimumFallHeight,
    );
    final double preferred = math.max(
      lowest,
      math.min(preferredRiseHeight, start.dy - _highestApexPosition),
    );
    TrajectoryTailArc arcAt(double height) => _risingAt(
      start: start,
      direction: direction,
      landing: landing,
      riseHeight: height,
      throughHorizontal: throughHorizontal,
    );
    bool isAcceptable(double height) {
      final TrajectoryTailArc arc = arcAt(height);
      return arc._isWideEnough(
            direction: throughHorizontal == null ? direction : null,
          ) &&
          arc._isLoopFree();
    }

    if (isAcceptable(preferred)) return arcAt(preferred);
    double accepted = lowest;
    double rejected = preferred;
    for (int round = 0; round < _searchRounds; round++) {
      final double middle = (accepted + rejected) / 2;
      if (isAcceptable(middle)) {
        accepted = middle;
      } else {
        rejected = middle;
      }
    }
    if (!isAcceptable(accepted)) {
      // 착지가 시작보다 높고 오르는 선에 붙어 정점 둘레가 좁으면: 착지에서 정점이 끝나는 (내려옴 없는) 상승 (헤어핀 방지)
      final double riseToLanding = start.dy - landing.dy;
      if (riseToLanding >= minimumRiseHeight) {
        return _risingAt(
          start: start,
          direction: direction,
          landing: landing,
          riseHeight: riseToLanding,
          throughHorizontal: throughHorizontal,
          isHorizontalMonotone: true,
        );
      }
    }
    final TrajectoryTailArc acceptedArc = arcAt(accepted);
    if (acceptedArc._isLoopFree()) return acceptedArc;
    // 가장 낮은 정점에서도 고리가 남으면 가로를 시작에서 착지까지 단조로 (오르내림이 겹치지 않게)
    return _risingAt(
      start: start,
      direction: direction,
      landing: landing,
      riseHeight: accepted,
      throughHorizontal: throughHorizontal,
      isHorizontalMonotone: true,
    );
  }

  /// 내려가던 꼬리: 점점 빨라지는 하강
  /// through: 진행 비율에서 지나게 할 자리 (꼬리 모양 점 끌기)
  factory TrajectoryTailArc.falling({
    required Offset start,
    required Offset direction,
    required Offset landing,
    ({double progress, Offset position})? through,
  }) {
    final Offset end = Offset(
      landing.dx,
      math.max(landing.dy, start.dy + minimumFallHeight),
    );
    final double drop = end.dy - start.dy;
    final double reach = end.dx - start.dx;
    double verticalSlope = drop * _descentStartRatio;
    double horizontalSlope = direction.dy > 0
        ? direction.dx / direction.dy * verticalSlope
        : reach;
    if (through != null) {
      // 감속이 반영된 진행 비율에서 지나게 함
      final double progressRatio = TrajectoryDescentDeceleration.progressOf(
        through.progress,
      );
      final double spread = progressRatio * (1 - progressRatio);
      verticalSlope =
          (through.position.dy -
              start.dy -
              drop * progressRatio * progressRatio) /
          spread;
      horizontalSlope =
          (through.position.dx -
              start.dx -
              reach * progressRatio * progressRatio) /
          spread;
    }
    return TrajectoryTailArc._(
      start: start,
      landing: end,
      riseHeight: 0,
      horizontalSlope: _limitSlope(horizontalSlope, reach),
      verticalSlope: verticalSlope.clamp(0.0, drop),
      apexProgress: 0,
    );
  }

  /// 시간 비율 > 위치 (하강 구간은 원근 감속 적용, 시작·정점 속도와 착지 시각은 그대로)
  Offset positionAt(double progress) {
    if (progress >= 1) return landing;
    final double progressRatio = TrajectoryDescentDeceleration.toDecelerated(
      math.max(0, progress),
      apexProgress: apexProgress,
    );
    return Offset(
      start.dx +
          _horizontalSlope * progressRatio +
          (landing.dx - start.dx - _horizontalSlope) *
              progressRatio *
              progressRatio,
      _verticalAt(progressRatio),
    );
  }

  double _verticalAt(double progressRatio) {
    if (riseHeight <= 0) {
      return start.dy +
          _verticalSlope * progressRatio +
          (landing.dy - start.dy - _verticalSlope) *
              progressRatio *
              progressRatio;
    }
    // 정점 하나인 포물선: 시작 0, 정점 apexProgress
    final double fromApex = (progressRatio - apexProgress) / apexProgress;
    return start.dy - riseHeight + riseHeight * fromApex * fromApex;
  }

  /// 높이가 정해진 상승 꼬리: 같은 포물선의 상승·하강 시간 비 > 시작 방향에 맞춘 가로 기울기 (isHorizontalMonotone: 시작에서 착지까지 직선 가로)
  static TrajectoryTailArc _risingAt({
    required Offset start,
    required Offset direction,
    required Offset landing,
    required double riseHeight,
    required double? throughHorizontal,
    bool isHorizontalMonotone = false,
  }) {
    final double fallHeight = landing.dy - start.dy + riseHeight;
    final double apexProgress =
        math.sqrt(riseHeight) / (math.sqrt(riseHeight) + math.sqrt(fallHeight));
    final double reach = landing.dx - start.dx;
    final double progressRatio = apexProgress;
    final double slope = isHorizontalMonotone
        ? reach
        : throughHorizontal == null
        ? _startSlope(direction, riseHeight, apexProgress) ?? reach
        : (throughHorizontal -
                  start.dx -
                  reach * progressRatio * progressRatio) /
              (progressRatio * (1 - progressRatio));
    return TrajectoryTailArc._(
      start: start,
      landing: landing,
      riseHeight: riseHeight,
      horizontalSlope: _limitSlope(slope, reach),
      verticalSlope: 0,
      apexProgress: apexProgress,
    );
  }

  /// 시작 방향을 지키는 가로 기울기 (오르는 방향이 아니면 null)
  static double? _startSlope(
    Offset direction,
    double riseHeight,
    double apexProgress,
  ) => direction.dy < 0
      ? direction.dx / direction.dy * (-2 * riseHeight / apexProgress)
      : null;

  /// 착지가 멀면 가로 단조, 가깝거나 반대편이면 시작 방향으로 벌렸다가 한 번만 돌아옴 (겹친 두 줄 방지)
  static double _limitSlope(double slope, double reach) {
    final double reachLimit = slope * reach > 0 ? 2 * reach.abs() : reach.abs();
    final double limit = math.max(reachLimit, _minimumTurnSlope);
    return slope.clamp(-limit, limit);
  }

  /// 시작 방향이 크게 꺾이지 않고, 정점 둘레 폭이 바늘보다 넓은지
  bool _isWideEnough({required Offset? direction}) {
    if (direction != null) {
      final double? wanted = _startSlope(direction, riseHeight, apexProgress);
      // 시작 세로 속도 대비 가로 기울기의 각 비교
      final double riseSpeed = 2 * riseHeight / apexProgress;
      if (wanted != null &&
          (math.atan(wanted / riseSpeed) -
                      math.atan(_horizontalSlope / riseSpeed))
                  .abs() >
              _maximumStartKinkRadians) {
        return false;
      }
    }
    final double apexSpeed =
        _horizontalSlope +
        2 * (landing.dx - start.dx - _horizontalSlope) * apexProgress;
    final double width =
        2 *
        apexSpeed.abs() *
        apexProgress *
        math.sqrt(_widthProbeDepth / riseHeight);
    return width >= _minimumApexWidth;
  }

  /// 선이 스스로 교차하지 않는지 (고리 판정: 일정 간격 표본의 이웃 아닌 두 선분이 교차하면 고리)
  bool _isLoopFree() {
    final List<Offset> samples = <Offset>[
      for (int index = 0; index <= _loopProbeSegmentCount; index++)
        positionAt(index / _loopProbeSegmentCount),
    ];
    for (int first = 0; first < _loopProbeSegmentCount; first++) {
      for (int second = first + 2; second < _loopProbeSegmentCount; second++) {
        if (_isCrossing(
          samples[first],
          samples[first + 1],
          samples[second],
          samples[second + 1],
        )) {
          return false;
        }
      }
    }
    return true;
  }

  static bool _isCrossing(Offset a, Offset b, Offset c, Offset d) {
    double side(Offset p, Offset q, Offset r) =>
        (q.dx - p.dx) * (r.dy - p.dy) - (q.dy - p.dy) * (r.dx - p.dx);
    return side(a, b, c) * side(a, b, d) < 0 &&
        side(c, d, a) * side(c, d, b) < 0;
  }
}
