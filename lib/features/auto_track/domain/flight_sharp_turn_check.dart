import 'dart:math' as math;

/// 연쇄 점 1개: 프레임, 원본 화소 좌표
typedef FramePixelPoint = ({int frame, double x, double y});

/// 비행 연쇄 급꺾임 검사 (#233): 빠르게 나는 공은 거의 곧게 감, 급꺾임은 공이 아닌 것을 잡은 것
/// 초반 걸음 안 급꺾임 = 사람에 가린 공 대신 잡은 클럽 머리 원호 / 뒤쪽 급꺾임 = 그 앞 점까지만 공
/// 판정: 빠른 두 걸음(원본 px/프레임 하한 이상) 사이 진행 방향이 프레임당 상한 넘게 꺾임
/// (튜닝·현장 영상 정상 연쇄 최대 6.3도/프레임, 클럽 머리 원호 22도/프레임)
abstract final class FlightSharpTurnCheck {
  // 클럽 머리 원호로 보는 초반 걸음 수
  static const int earlyStepCount = 6;
  // 꺾임을 따질 최소 걸음 속도 (원본 px/프레임): 느린 정점 근처 흔들림 제외
  static const double minimumStepSpeedPixels = 30;
  // 허용 진행 방향 꺾임 (도/프레임)
  static const double maximumTurnDegreesPerFrame = 15;

  /// 연쇄(프레임순, 원본 px) > 클럽 머리 원호면 true
  static bool isClubHeadArc(List<FramePixelPoint> chain) {
    final int keptCount = countPointsBeforeSharpTurn(chain);
    return keptCount < chain.length && keptCount <= earlyStepCount;
  }

  /// 연쇄(프레임순, 원본 px) > 첫 급꺾임 점까지의 점 수 (급꺾임 없으면 전체 길이)
  static int countPointsBeforeSharpTurn(List<FramePixelPoint> chain) {
    for (int step = 1; step < chain.length - 1; step++) {
      final double? turn = _turnDegreesPerFrame(
        chain[step - 1],
        chain[step],
        chain[step + 1],
      );
      // 꺾인 자리(step)까지 공, 그 뒤 점부터 버림
      if (turn != null && turn > maximumTurnDegreesPerFrame) return step + 1;
    }
    return chain.length;
  }

  /// 두 걸음 진행 방향 꺾임 (도/프레임), 한 걸음이라도 느리면 null
  static double? _turnDegreesPerFrame(
    FramePixelPoint first,
    FramePixelPoint middle,
    FramePixelPoint last,
  ) {
    final int firstGap = middle.frame - first.frame;
    final int secondGap = last.frame - middle.frame;
    if (firstGap <= 0 || secondGap <= 0) return null;
    final double firstX = (middle.x - first.x) / firstGap;
    final double firstY = (middle.y - first.y) / firstGap;
    final double secondX = (last.x - middle.x) / secondGap;
    final double secondY = (last.y - middle.y) / secondGap;
    final double slowerSpeed = math.min(
      math.sqrt(firstX * firstX + firstY * firstY),
      math.sqrt(secondX * secondX + secondY * secondY),
    );
    if (slowerSpeed < minimumStepSpeedPixels) return null;
    final double turnDegrees =
        math
            .atan2(
              firstX * secondY - firstY * secondX,
              firstX * secondX + firstY * secondY,
            )
            .abs() *
        180 /
        math.pi;
    return turnDegrees / ((firstGap + secondGap) / 2);
  }
}
