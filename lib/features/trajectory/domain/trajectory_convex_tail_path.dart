import 'dart:math' as math;
import 'dart:ui';

/// 착지까지 꼬리의 가로 모양 (#625): 3차 베지어 2개(상승, 하강)를 잇고 세로 위치로 가로를 읽음
/// 조절 다각형이 볼록해 한 방향으로만 휨: 관측 끝 접선 > 둥근 정점(수평 접선) > 착지
class TrajectoryConvexTailPath {
  const TrajectoryConvexTailPath._({
    required _Cubic ascent,
    required _Cubic descent,
  }) : _ascent = ascent,
       _descent = descent;

  // 접선 교점까지 조절점이 나가는 비율 (원호에 가까운 값)
  static const double _roundness = 0.55;
  // 정점 반폭 하한: 상승 높이·하강 낙차 대비 (좁으면 정점이 각져 보임), 착지 가로 거리 대비
  static const double _minimumApexWidthPerRise = 0.8;
  static const double _minimumApexWidthPerDrop = 0.18;
  static const double _apexWidthPerReach = 0.25;
  // 하강 둘째 조절점의 깊이 상한: 정점에서 나간 길이 대비 (깊으면 정점이 뾰족해짐)
  static const double _arrivingDepthPerOutward = 2.5;
  // 관측 끝 방향의 가로/세로 기울기 상한
  static const double _maximumSlope = 2;
  // 접선이 가운데보다 더 나갈 때 정점이 접선 교점에서 더 나가는 배율
  static const double _minimumOvershoot = 1.3;
  // 하강 끝 조절점의 낙차 비율 (착지로 거의 수직으로 내려옴)
  static const double _landingControlDropShare = 0.55;
  // 이미 내려오는 중: 착지가 앞일 때 조절점이 나가는 비율
  static const double _forwardControlShare = 0.7;
  // 착지 반대쪽으로 가던 속도: 그 속도로 더 가는 시간(초), 반대 모양으로 다 바뀌는 속도(화면 비율/초)
  static const double _backwardCarrySeconds = 1;
  static const double _fullBackwardSpeed = 0.15;
  // 낙하 속도가 낙차의 이 비율(/초) 이하면 정점 부근으로 봄
  static const double _flatFallShare = 0.15;
  // 이미 내려오는 중: 조절점이 접선을 따라 내려가는 낙차 비율 상한
  static const double _fallingControlDropShare = 0.6;

  final _Cubic _ascent;
  final _Cubic _descent;

  /// 정점이 앞에 있는 꼬리: velocity = 관측 끝 속도 (화면 비율/초, 이음새 방향)
  factory TrajectoryConvexTailPath.overApex({
    required Offset start,
    required double apexY,
    required Offset velocity,
    required Offset landing,
  }) {
    final double rise = start.dy - apexY;
    final double drop = landing.dy - apexY;
    final double slope = velocity.dy < 0
        ? (velocity.dx / -velocity.dy).clamp(-_maximumSlope, _maximumSlope)
        : 0;
    final double direction = landing.dx >= start.dx ? 1 : -1;
    final double sideReach = (landing.dx - start.dx).abs();
    // 접선과 정점 수평선의 교점: 관측 끝 방향을 그대로 잇는 조절점
    final Offset corner = Offset(start.dx + slope * rise, apexY);
    final double apexReach = _toApexReach(
      tangentReach: direction * (corner.dx - start.dx),
      sideReach: sideReach,
      rise: rise,
      drop: drop,
    );
    final Offset apex = Offset(start.dx + direction * apexReach, apexY);
    // 하강은 착지까지의 남은 거리만큼, 접선이 가운데를 넘길 때만 그만큼 더 나감
    final double beyondMiddle = math.max(
      0,
      direction * (corner.dx - start.dx) - sideReach / 2,
    );
    final double outward = math.max(
      _roundness * math.max(0, sideReach - apexReach),
      math.min(_roundness * direction * (apex.dx - corner.dx), beyondMiddle),
    );
    final Offset leaving = Offset(apex.dx + direction * outward, apexY);
    // 좁은 아치: 관측선이 착지 쪽으로 기울어도 정점 앞 둥근 폭을 남김 (옆으로 멀면 0)
    final double narrowWidth = math.max(
      0,
      math.min(apexReach, 2 * _toMinimumWidth(rise, drop) - sideReach),
    );
    final double incoming =
        _roundness *
        math.max(apexReach - direction * (corner.dx - start.dx), narrowWidth);
    final double depth = math.min(
      _landingControlDropShare * drop,
      _arrivingDepthPerOutward * outward,
    );
    // 착지가 조절점보다 안쪽이면 착지 방향으로 곧게 내려옴 (휨 방향이 뒤집히지 않게)
    final Offset arriving = direction * (landing.dx - leaving.dx) >= 0
        ? Offset(landing.dx, apexY + depth)
        : Offset.lerp(leaving, landing, drop > 0 ? depth / drop : 0.5)!;
    return TrajectoryConvexTailPath._(
      ascent: _Cubic(
        start,
        Offset.lerp(start, corner, _roundness)!,
        Offset(apex.dx - direction * incoming, apexY),
        apex,
      ),
      descent: _Cubic(apex, leaving, arriving, landing),
    );
  }

  /// 관측 끝에서 정점까지의 착지 쪽 가로 거리: 옆으로 멀면 거리의 1/4, 가까우면 가운데 (tangentReach 음수 = 반대로 진행)
  /// 착지가 바로 아래로 갈수록 좌우 어느 쪽 식이든 접선 교점으로 모임 (끌 때 튀지 않음)
  static double _toApexReach({
    required double tangentReach,
    required double sideReach,
    required double rise,
    required double drop,
  }) {
    final double width = math.max(
      math.min(_toMinimumWidth(rise, drop), sideReach / 2),
      _apexWidthPerReach * sideReach,
    );
    if (tangentReach < 0) {
      return tangentReach + math.min(sideReach, -tangentReach) + width;
    }
    return math.max(
      tangentReach * _minimumOvershoot,
      math.min(tangentReach + width, sideReach / 2),
    );
  }

  // 정점 반폭 하한 (높이·낙차 비율)
  static double _toMinimumWidth(double rise, double drop) => math.max(
    _minimumApexWidthPerRise * rise,
    _minimumApexWidthPerDrop * drop,
  );

  /// 이미 내려오는 중인 꼬리: 조절점은 관측 끝 접선 위 (velocity = 화면 비율/초)
  factory TrajectoryConvexTailPath.falling({
    required Offset start,
    required Offset velocity,
    required Offset landing,
  }) {
    final double drop = landing.dy - start.dy;
    // 낙하가 거의 시작 전(정점 부근): 접선 방향이 잡음이라 수평 접선의 내려오는 곡선
    if (velocity.dy <= _flatFallShare * drop) {
      return TrajectoryConvexTailPath._fromApex(start: start, speed: velocity.dx, landing: landing);
    }
    final double direction = velocity.dx != 0
        ? velocity.dx.sign
        : (landing.dx >= start.dx ? 1 : -1);
    final double forward = direction * (landing.dx - start.dx);
    double seconds = _fallingControlDropShare * drop / velocity.dy;
    // 착지가 앞이면 조절점이 착지 가로 위치를 넘지 않음
    if (forward > 0 && velocity.dx.abs() > 0) {
      seconds = math.min(seconds, forward / velocity.dx.abs());
    }
    return _fromQuadratic(start, start + velocity * seconds, landing);
  }

  /// 정점 부근에서 착지까지: 착지 쪽 둥근 곡선, 반대로 가던 속도(speed)만큼만 더 나갔다 돌아옴
  /// 반대 폭은 착지 거리가 아니라 속도에 비례, 속도 0 앞뒤가 이어짐
  factory TrajectoryConvexTailPath._fromApex({
    required Offset start,
    required double speed,
    required Offset landing,
  }) {
    final double toward = landing.dx >= start.dx ? 1 : -1;
    final double side = (landing.dx - start.dx).abs();
    final Offset control = Offset(
      start.dx + toward * _forwardControlShare * side,
      start.dy,
    );
    // 첫 조절점의 착지 쪽 거리 (음수 = 착지 반대쪽)
    final double backwardSpeed = math.max(0, -speed * toward);
    final double leaving = lerpDouble(
      2 / 3 * _forwardControlShare * side,
      -math.min(side, backwardSpeed * _backwardCarrySeconds),
      math.min(1, backwardSpeed / _fullBackwardSpeed),
    )!;
    return TrajectoryConvexTailPath._(
      ascent: _Cubic(start, start, start, start),
      descent: _Cubic(
        start,
        Offset(start.dx + toward * leaving, start.dy),
        Offset.lerp(landing, control, 2 / 3)!,
        landing,
      ),
    );
  }

  /// 2차 베지어를 같은 모양의 3차로 (내려오는 중 꼬리는 상승 구간 없음)
  static TrajectoryConvexTailPath _fromQuadratic(
    Offset from,
    Offset control,
    Offset to,
  ) => TrajectoryConvexTailPath._(
    ascent: _Cubic(from, from, from, from),
    descent: _Cubic(
      from,
      Offset.lerp(from, control, 2 / 3)!,
      Offset.lerp(to, control, 2 / 3)!,
      to,
    ),
  );

  /// 정점 앞(isAscending) 또는 뒤에서 세로 y의 가로 위치
  double xAt(double y, {required bool isAscending}) =>
      (isAscending ? _ascent : _descent).xAt(y);
}

/// 세로가 한 방향으로만 변하는 3차 베지어: 세로 y > 가로 x
class _Cubic {
  const _Cubic(this.from, this.leaving, this.arriving, this.to);

  // 이분법 횟수 (화면 비율 1e-9 수준)
  static const int _bisectionCount = 30;

  final Offset from;
  final Offset leaving;
  final Offset arriving;
  final Offset to;

  double xAt(double y) {
    final bool isRising = to.dy < from.dy;
    double low = 0;
    double high = 1;
    for (int count = 0; count < _bisectionCount; count++) {
      final double middle = (low + high) / 2;
      final double value = _toBezier(
        middle,
        from.dy,
        leaving.dy,
        arriving.dy,
        to.dy,
      );
      if ((value > y) == isRising) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return _toBezier(
      (low + high) / 2,
      from.dx,
      leaving.dx,
      arriving.dx,
      to.dx,
    );
  }

  static double _toBezier(double u, double a, double b, double c, double d) {
    final double v = 1 - u;
    return v * v * v * a + 3 * v * v * u * b + 3 * v * u * u * c + u * u * u * d;
  }
}
