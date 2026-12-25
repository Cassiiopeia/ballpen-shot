import 'dart:math' as math;
import 'dart:ui';

/// 꼭대기에서 돌아 내려오는 선 (#625): 시작·꼭대기·착지 3점 > 꼭대기는 가로 접선, 착지는 수직 낙하인 두 3차 곡선
/// 착지가 꼭대기 뒤로 와서 좌우가 뒤집혀도 꼭대기가 둥글고 세 점을 모두 지남
abstract final class TrajectoryApexTurn {
  // 한 구간 표본 칸 수
  static const int samplesPerSegment = 24;
  // 좌우가 뒤집혔다고 보는 최소 이동 (화면 비율): 손으로 찍은 점의 흔들림은 제외
  static const double _minimumReversedShift = 0.02;
  // 내려가는 폭 대비 꼭대기 가로 접선의 최소 비율
  static const double _minimumSweepShare = 0.8;

  /// 착지가 꼭대기 뒤로 넘어가 좌우가 뒤집혔는지 (시간순 점, 꼭대기는 양끝이 아닌 가장 높은 점)
  static bool isLandingPastApex(List<Offset> positions) =>
      toReversedShift(positions) > 0;

  /// 좌우가 뒤집힌 폭: 흔들림 기준을 넘는 만큼 (화면 비율, 뒤집히지 않았으면 0)
  static double toReversedShift(List<Offset> positions) {
    final Offset apex = positions.reduce(
      (Offset highest, Offset position) =>
          position.dy < highest.dy ? position : highest,
    );
    final double rise = apex.dx - positions.first.dx;
    final double fall = positions.last.dx - apex.dx;
    if (rise * fall >= 0) return 0;
    return math.max(
      0,
      math.min(rise.abs(), fall.abs()) - _minimumReversedShift,
    );
  }

  /// 가운데 점이 시작·착지보다 높은지 (화면 y 는 아래가 +)
  static bool canTurnAt(Offset start, Offset apex, Offset landing) =>
      apex.dy < start.dy && apex.dy < landing.dy;

  /// 표본 2 * samplesPerSegment + 1개, samplesPerSegment 번째가 꼭대기
  static List<Offset> toSamples(Offset start, Offset apex, Offset landing) {
    final Offset rise = apex - start;
    final Offset apexTangent = Offset(
      _toApexSweep(rise.dx, landing.dx - apex.dx),
      0,
    );
    return <Offset>[
      for (int step = 0; step < samplesPerSegment; step++)
        _hermite(
          start,
          Offset(rise.dx, 2 * rise.dy),
          apex,
          apexTangent,
          step / samplesPerSegment,
        ),
      for (int step = 0; step <= samplesPerSegment; step++)
        _hermite(
          apex,
          apexTangent,
          landing,
          Offset(0, 2 * (landing.dy - apex.dy)),
          step / samplesPerSegment,
        ),
    ];
  }

  // 꼭대기 가로 접선: 오르는 폭이 좁아도 내려가는 폭에 견줘 남겨 뾰족해지지 않게 함 (방향은 오르는 쪽)
  static double _toApexSweep(double rise, double fall) {
    final double length = math.max(rise.abs(), fall.abs() * _minimumSweepShare);
    return rise != 0 ? length * rise.sign : -length * fall.sign;
  }

  static Offset _hermite(
    Offset from,
    Offset fromTangent,
    Offset to,
    Offset toTangent,
    double ratio,
  ) {
    final double squared = ratio * ratio;
    final double cubed = squared * ratio;
    return from * (2 * cubed - 3 * squared + 1) +
        fromTangent * (cubed - 2 * squared + ratio) +
        to * (-2 * cubed + 3 * squared) +
        toTangent * (cubed - squared);
  }
}
