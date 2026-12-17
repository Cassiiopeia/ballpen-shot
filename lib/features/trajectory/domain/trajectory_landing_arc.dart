import 'dart:math' as math;
import 'dart:ui';

/// 착지까지의 예측 구간 모양: 관측 끝에서 관측 방향으로 출발하는 3차 베지어 하나 (#555)
/// 착지에 대해 연속(작게 끌면 작게 변함), 세로 방향 전환 1회 이하, 가로 방향 전환 1회 이하
class TrajectoryLandingArc {
  const TrajectoryLandingArc._(
    this.start,
    this.firstControl,
    this.secondControl,
    this.landing,
  );

  // 제어점 상한: 정점이 화면 안 (화면 세로 비율)
  static const double _highestPosition = 0.02;
  // 착지가 시작 가로 근처일 때도 남기는 시작 제어 길이 (바늘 꺾임 방지)
  static const double _turnHandle = 0.1;
  // 이보다 가파르게 아래로 출발하면 내려가던 공 (방향 벡터 세로 성분)
  static const double fallingDirection = 0.35;
  // 착지 직전 최소 낙차, 착지 접선의 가로 / 세로 상한, 내려가던 시작의 최소 낙차
  static const double _minimumEndDrop = 0.06;
  static const double _maximumEndSlant = 0.5;
  static const double _minimumFallDrop = 0.04;
  // 예측이 없던 타구의 기본 모양 (시작~착지 거리에 대한 비)
  static const double _defaultHandleRatio = 0.4;
  static const double _defaultRiseRatio = 0.3;

  final Offset start;
  final Offset firstControl;
  final Offset secondControl;
  final Offset landing;

  /// handle: 시작 방향 제어 길이, secondOffset: 착지에서 둘째 제어점까지, direction: 시작 진행 방향(단위 벡터)
  factory TrajectoryLandingArc.shaped({
    required Offset start,
    required Offset direction,
    required Offset landing,
    required double handle,
    required Offset secondOffset,
  }) {
    final bool isFalling = direction.dy > fallingDirection;
    final Offset end = _toReachableLanding(start, direction, landing);
    // 착지가 출발 바로 곁이면 고정 길이들도 거리에 비례해 줄임 (제자리면 점 하나)
    final double reach = (end - start).distance;
    double length = math.min(math.max(0, handle), reach);
    // 착지 가로를 지나쳤다가 되돌아오지 않게 (착지가 가로로 가까우면 방향을 돌릴 길이만 남김)
    if (direction.dx != 0) {
      length = math.min(
        length,
        math.max(
          math.min(_turnHandle, reach / 2),
          (end.dx - start.dx).abs() / direction.dx.abs(),
        ),
      );
    }
    if (isFalling) {
      length = math.min(length, (end.dy - start.dy) / direction.dy * 0.8);
    } else if (direction.dy < 0) {
      length = math.min(
        length,
        math.max(0, start.dy - _highestPosition) / -direction.dy,
      );
    }
    final Offset first = start + direction * length;
    final Offset wanted = end + secondOffset;
    final double vertical = isFalling
        ? wanted.dy.clamp(math.min(first.dy, end.dy), end.dy)
        : math.min(
            math.max(wanted.dy, _highestPosition),
            end.dy - math.min(_minimumEndDrop, reach * 0.3),
          );
    // 착지에는 위에서 내려와 닿음 (옆으로 닿지 않음)
    final double slant = (end.dy - vertical) * _maximumEndSlant;
    return TrajectoryLandingArc._(
      start,
      first,
      Offset(
        wanted.dx.clamp(
          math.max(math.min(first.dx, end.dx), end.dx - slant),
          math.min(math.max(first.dx, end.dx), end.dx + slant),
        ),
        vertical,
      ),
      end,
    );
  }

  /// 끈 자리 > 공이 닿을 수 있는 착지: 가로로 날던 공은 뒤로 돌아오지 않고, 내려가던 공은 지금 높이보다 위에 떨어지지 않음
  static Offset _toReachableLanding(
    Offset start,
    Offset direction,
    Offset landing,
  ) {
    final bool isLevel =
        direction.dy > -fallingDirection &&
        direction.dx.abs() > direction.dy.abs();
    final double horizontal = !isLevel
        ? landing.dx
        : direction.dx > 0
        ? math.max(landing.dx, start.dx)
        : math.min(landing.dx, start.dx);
    return Offset(
      horizontal,
      direction.dy > fallingDirection
          ? math.max(landing.dy, start.dy + _minimumFallDrop)
          : landing.dy,
    );
  }

  /// 예측이 없던 타구: 거리 비율로 정한 모양
  factory TrajectoryLandingArc.natural({
    required Offset start,
    required Offset direction,
    required Offset landing,
  }) {
    final double distance = (landing - start).distance;
    final bool isFalling = direction.dy > fallingDirection;
    final double verticalOffset = isFalling
        ? -(landing.dy - start.dy) * 0.5
        : math.min(start.dy, landing.dy) -
              distance * _defaultRiseRatio -
              landing.dy;
    return TrajectoryLandingArc.shaped(
      start: start,
      direction: direction,
      landing: landing,
      handle: distance * _defaultHandleRatio,
      secondOffset: Offset(
        (start.dx - landing.dx) * _defaultRiseRatio,
        verticalOffset,
      ),
    );
  }

  /// 지금 꼬리 점(ratios: 길이 비율)에 가장 가까운 시작 제어 길이·둘째 제어점 (최소제곱)
  static ({double handle, Offset secondOffset}) fit({
    required Offset start,
    required Offset direction,
    required List<Offset> positions,
    required List<double> ratios,
  }) {
    final Offset landing = positions.last;
    double firstSquares = 0;
    double mixed = 0;
    double secondSquares = 0;
    Offset firstResidual = Offset.zero;
    Offset secondResidual = Offset.zero;
    for (int index = 0; index < positions.length; index++) {
      final double ratio = ratios[index];
      final double rest = 1 - ratio;
      final double first = 3 * rest * rest * ratio;
      final double second = 3 * rest * ratio * ratio;
      final Offset residual =
          positions[index] -
          start * (rest * rest * rest + first) -
          landing * (ratio * ratio * ratio);
      firstSquares += first * first;
      mixed += first * second;
      secondSquares += second * second;
      firstResidual += residual * first;
      secondResidual += residual * second;
    }
    if (secondSquares <= 0) {
      return (handle: 0, secondOffset: Offset.zero);
    }
    final double denominator = firstSquares - mixed * mixed / secondSquares;
    final Offset reduced =
        firstResidual - secondResidual * (mixed / secondSquares);
    final double handle = denominator <= 0
        ? 0
        : math.max(
            0,
            (direction.dx * reduced.dx + direction.dy * reduced.dy) /
                denominator,
          );
    final Offset second =
        (secondResidual - direction * (handle * mixed)) / secondSquares;
    return (handle: handle, secondOffset: second - landing);
  }

  /// 매개변수 0..1 > 위치
  Offset positionAt(double ratio) {
    final double rest = 1 - ratio;
    return start * (rest * rest * rest) +
        firstControl * (3 * rest * rest * ratio) +
        secondControl * (3 * rest * ratio * ratio) +
        landing * (ratio * ratio * ratio);
  }
}
