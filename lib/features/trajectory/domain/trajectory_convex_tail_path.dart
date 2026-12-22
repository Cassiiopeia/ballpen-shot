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
  // 착지가 이보다 가까우면 착지 쪽 대신 관측 진행 쪽으로 돎 (화면 비율)
  static const double _minimumSideReach = 0.03;
  // 하강 끝 조절점의 낙차 비율 (착지로 거의 수직으로 내려옴)
  static const double _landingControlDropShare = 0.55;
  // 이미 내려오는 중: 착지가 앞/뒤일 때 조절점이 나가는 비율
  static const double _forwardControlShare = 0.7;
  static const double _backwardControlShare = 1;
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
    final double slope = velocity.dy < 0
        ? (velocity.dx / -velocity.dy).clamp(-_maximumSlope, _maximumSlope)
        : 0;
    final double reach = landing.dx - start.dx;
    final double direction = reach.abs() >= _minimumSideReach
        ? reach.sign
        : (slope < 0 ? -1 : 1);
    // 접선과 정점 수평선의 교점: 관측 끝 방향을 그대로 잇는 조절점
    final Offset corner = Offset(start.dx + slope * rise, apexY);
    final double apexX =
        start.dx +
        direction *
            (math.max(0, direction * (corner.dx - start.dx)) +
                <double>[
                  _minimumApexWidthPerRise * rise,
                  _minimumApexWidthPerDrop * (landing.dy - apexY),
                  _apexWidthPerReach * reach.abs(),
                ].reduce(math.max));
    final Offset apex = Offset(apexX, apexY);
    final double outward = math.max(
      _roundness * direction * (apexX - corner.dx),
      _roundness * direction * (landing.dx - apexX),
    );
    final Offset leaving = Offset(apexX + direction * outward, apexY);
    final double drop = landing.dy - apexY;
    final double depth = math.min(
      _landingControlDropShare * drop,
      _arrivingDepthPerOutward * outward.abs(),
    );
    // 착지가 조절점보다 안쪽이면 착지 방향으로 곧게 내려옴 (휨 방향이 뒤집히지 않게)
    final Offset arriving = direction * (landing.dx - leaving.dx) >= 0
        ? Offset(landing.dx, apexY + depth)
        : Offset.lerp(leaving, landing, drop > 0 ? depth / drop : 0.5)!;
    return TrajectoryConvexTailPath._(
      ascent: _Cubic(
        start,
        Offset.lerp(start, corner, _roundness)!,
        Offset.lerp(apex, corner, _roundness)!,
        apex,
      ),
      descent: _Cubic(apex, leaving, arriving, landing),
    );
  }

  /// 이미 내려오는 중인 꼬리: 조절점은 관측 끝 접선 위 (velocity = 화면 비율/초)
  factory TrajectoryConvexTailPath.falling({
    required Offset start,
    required Offset velocity,
    required Offset landing,
  }) {
    final double direction = velocity.dx != 0
        ? velocity.dx.sign
        : (landing.dx >= start.dx ? 1 : -1);
    final double drop = landing.dy - start.dy;
    final double forward = direction * (landing.dx - start.dx);
    // 낙하가 거의 시작 전(정점 부근): 접선 방향이 잡음이라 수평 접선의 내려오는 곡선
    if (velocity.dy <= _flatFallShare * drop) {
      final double reach = forward >= 0
          ? _forwardControlShare * forward
          : -_backwardControlShare * forward;
      return _fromQuadratic(
        start,
        Offset(start.dx + direction * reach, start.dy),
        landing,
      );
    }
    double seconds = _fallingControlDropShare * drop / velocity.dy;
    // 착지가 앞이면 조절점이 착지 가로 위치를 넘지 않음
    if (forward > 0 && velocity.dx.abs() > 0) {
      seconds = math.min(seconds, forward / velocity.dx.abs());
    }
    return _fromQuadratic(start, start + velocity * seconds, landing);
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
