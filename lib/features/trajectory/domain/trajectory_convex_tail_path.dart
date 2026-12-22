import 'dart:math' as math;
import 'dart:ui';

/// 착지까지 꼬리의 가로 모양 (#625): 2차 베지어(변곡점 없음)로 잇고 세로 위치로 가로를 읽음
/// 상승 > 정점: 관측 끝의 방향 접선 > 정점 수평 접선, 정점 > 착지: 정점 수평 접선 > 착지
/// 정점은 착지와 무관하게 고정, 착지가 정점 뒤쪽이면 앞으로 한 번 나갔다 돌아옴 (S자 없음)
class TrajectoryConvexTailPath {
  const TrajectoryConvexTailPath._({
    required Offset start,
    required Offset apex,
    required double ascentControlX,
    required double descentControlX,
    required double descentControlY,
    required Offset landing,
  }) : _start = start,
       _apex = apex,
       _ascentControlX = ascentControlX,
       _descentControlX = descentControlX,
       _descentControlY = descentControlY,
       _landing = landing;

  // 착지가 앞일 때 / 뒤일 때 내려오는 쪽 조절점이 정점에서 나가는 비율 (가로 거리 대비)
  static const double _forwardControlShare = 0.7;
  static const double _backwardControlShare = 1;
  // 반대쪽으로 돌아설 때 정점이 접선 교점에서 착지 쪽으로 나가는 비율 (작으면 정점이 각져 보임)
  static const double _turningApexShare = 0.45;
  // 낙하 속도가 낙차의 이 비율(/초) 이하면 정점 부근으로 봄
  static const double _flatFallShare = 0.15;
  // 이미 내려오는 중: 조절점이 접선을 따라 내려가는 낙차 비율 상한
  static const double _fallingControlDropShare = 0.6;

  final Offset _start;
  final Offset _apex;
  final double _ascentControlX;
  final double _descentControlX;
  final double _descentControlY;
  final Offset _landing;

  /// 정점이 앞에 있는 꼬리: horizontalReach = 관측 끝 가로 속도 x 정점까지 시간
  factory TrajectoryConvexTailPath.overApex({
    required Offset start,
    required double apexY,
    required double horizontalReach,
    required Offset landing,
  }) {
    final double controlX = start.dx + horizontalReach / 2;
    final double lean = _toDirection(horizontalReach, start, landing);
    // 착지가 관측 진행의 반대쪽 멀리: 낙하 방향은 착지 쪽 (접선은 그대로, 정점에서 돌아섬)
    final bool isTurningBack =
        lean * (landing.dx - start.dx) < 0 &&
        (landing.dx - start.dx).abs() > 2 * horizontalReach.abs();
    final double direction = isTurningBack ? -lean : lean;
    // 상승 구간은 착지와 무관: 관측 끝 속도 그대로의 포물선 (정점 가로 위치 고정)
    final double apexX = isTurningBack
        ? controlX +
              direction *
                  math.max(
                    horizontalReach.abs() / 2,
                    _turningApexShare * (landing.dx - controlX).abs(),
                  )
        : start.dx + horizontalReach;
    return TrajectoryConvexTailPath._(
      start: start,
      apex: Offset(apexX, apexY),
      ascentControlX: controlX,
      descentControlX:
          apexX + direction * _toControlReach(direction, apexX, landing.dx),
      descentControlY: apexY,
      landing: landing,
    );
  }

  /// 이미 내려오는 중인 꼬리: 조절점은 관측 끝 접선 위 (velocity = 화면 비율/초)
  factory TrajectoryConvexTailPath.falling({
    required Offset start,
    required Offset velocity,
    required Offset landing,
  }) {
    final double direction = _toDirection(velocity.dx, start, landing);
    final double drop = landing.dy - start.dy;
    final double forward = direction * (landing.dx - start.dx);
    // 낙하가 거의 시작 전(정점 부근): 접선 방향이 잡음이라 수평 접선의 내려오는 곡선
    if (velocity.dy <= _flatFallShare * drop) {
      return TrajectoryConvexTailPath._(
        start: start,
        apex: start,
        ascentControlX: start.dx,
        descentControlX:
            start.dx +
            direction * _toControlReach(direction, start.dx, landing.dx),
        descentControlY: start.dy,
        landing: landing,
      );
    }
    double seconds = _fallingControlDropShare * drop / velocity.dy;
    // 착지가 앞이면 조절점이 착지 가로 위치를 넘지 않음
    if (forward > 0 && velocity.dx.abs() > 0) {
      seconds = math.min(seconds, forward / velocity.dx.abs());
    }
    final Offset control = start + velocity * seconds;
    return TrajectoryConvexTailPath._(
      start: start,
      apex: start,
      ascentControlX: start.dx,
      descentControlX: control.dx,
      descentControlY: control.dy,
      landing: landing,
    );
  }

  static double _toDirection(double speed, Offset start, Offset landing) {
    if (speed != 0) return speed.sign;
    return landing.dx >= start.dx ? 1 : -1;
  }

  static double _toControlReach(double direction, double fromX, double toX) {
    final double forward = direction * (toX - fromX);
    return forward >= 0
        ? _forwardControlShare * forward
        : -_backwardControlShare * forward;
  }

  /// 정점 앞(isAscending) 또는 뒤에서 세로 y의 가로 위치
  double xAt(double y, {required bool isAscending}) {
    if (isAscending) {
      final double rise = _start.dy - _apex.dy;
      final double remaining = rise <= 0
          ? 0
          : math.sqrt(((y - _apex.dy) / rise).clamp(0.0, 1.0));
      return _toBezier(1 - remaining, _start.dx, _ascentControlX, _apex.dx);
    }
    // 세로 2차 베지어를 진행 비율 u로 풂: a u^2 + b u + c = 0
    final double a = _apex.dy - 2 * _descentControlY + _landing.dy;
    final double b = 2 * (_descentControlY - _apex.dy);
    final double c = _apex.dy - y;
    final double u = a.abs() < 1e-9
        ? (b.abs() < 1e-9 ? 1 : -c / b)
        : (-b + math.sqrt(math.max(0, b * b - 4 * a * c))) / (2 * a);
    return _toBezier(
      u.clamp(0.0, 1.0),
      _apex.dx,
      _descentControlX,
      _landing.dx,
    );
  }

  static double _toBezier(double u, double from, double control, double to) =>
      (1 - u) * (1 - u) * from + 2 * u * (1 - u) * control + u * u * to;
}
