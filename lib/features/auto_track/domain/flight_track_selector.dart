import 'dart:math' as math;

import 'flight_dot_settings.dart';
import 'flight_dot_types.dart';

/// 선택된 경로: 시간순 점, 점수, 디봇 판정, 선택된 경로의 추적이 끝났는지
typedef SelectedFlightTrack = ({
  List<LinkedFlightDot> points,
  double score,
  bool isDebris,
  bool isTerminated,
});

/// 다중 시작 경로 선택: 단일 빔 + 이탈 직후 후보마다 시작한 빔 > 길고 매끄럽고 높이 오른 경로 (디봇·잔디 조각 벌점)
abstract final class FlightTrackSelector {
  /// 경로들 중 점수 최고 (같은 경로는 한 번만 평가)
  static SelectedFlightTrack pickBest(
    List<FlightLink> links, {
    required double ballX,
    required double ballY,
    required int impactFrame,
  }) {
    SelectedFlightTrack best = (
      points: const <LinkedFlightDot>[],
      score: double.negativeInfinity,
      isDebris: false,
      isTerminated: true,
    );
    final Set<String> seenSignatures = <String>{};
    for (final FlightLink link in links) {
      if (link.points.isEmpty || !seenSignatures.add(_signature(link.points))) {
        continue;
      }
      final (double score, bool isDebris) = evaluate(
        link.points,
        ballX,
        ballY,
        impactFrame,
      );
      if (score > best.score) {
        best = (
          points: link.points,
          score: score,
          isDebris: isDebris,
          isTerminated: link.isTerminated,
        );
      }
    }
    return best;
  }

  /// 시작 후보: +1..+탐색 구간 공 위쪽 원뿔 안 후보 > 응답 + 상승 속도 순 상위
  static List<FlightSeed> collectStarts(
    Map<int, List<FlightDot>> candidatesByFrame,
    double ballX,
    double ballY,
    int impactFrame,
  ) {
    final List<(double, FlightSeed)> ranked = <(double, FlightSeed)>[];
    for (
      int frameIndex = impactFrame + 1;
      frameIndex <= impactFrame + FlightDotSettings.startSearchFrames;
      frameIndex++
    ) {
      final int elapsed = frameIndex - impactFrame;
      for (final FlightDot dot
          in candidatesByFrame[frameIndex] ?? const <FlightDot>[]) {
        final double rise = ballY - dot.y;
        final bool isInCone =
            rise >= FlightDotSettings.firstMinimumRisePixels &&
            (dot.x - ballX).abs() <=
                FlightDotSettings.firstConeSlope * rise +
                    FlightDotSettings.firstConeMargin &&
            _distance(dot.x - ballX, dot.y - ballY) <=
                FlightDotSettings.firstMaximumStepPixels * elapsed;
        if (!isInCone) continue;
        final double rank =
            math.min(dot.response.abs(), FlightDotSettings.responseCap) +
            math.min(
              FlightDotSettings.firstSpeedBonusRatio * rise / elapsed,
              FlightDotSettings.firstSpeedBonusCap,
            );
        ranked.add((rank, (frameIndex: frameIndex, dot: dot)));
      }
    }
    ranked.sort(
      ((double, FlightSeed) first, (double, FlightSeed) second) =>
          second.$1.compareTo(first.$1),
    );
    return <FlightSeed>[
      for (final (double, FlightSeed) entry in ranked.take(
        FlightDotSettings.maximumStartCandidates,
      ))
        entry.$2,
    ];
  }

  /// 경로 점수: 검출 수 x (1 - 거칠기) + 상승 가산 - 디봇 벌점 > (점수, 디봇 여부)
  static (double, bool) evaluate(
    List<LinkedFlightDot> points,
    double ballX,
    double ballY,
    int impactFrame,
  ) {
    final int length = points.length;
    final double rise =
        ballY -
        points.map((LinkedFlightDot point) => point.dot.y).reduce(math.min);
    final double roughness = length >= 3 ? measureRoughness(points) : 1.0;
    final FlightDot first = points.first.dot;
    final double firstDistance = _distance(first.x - ballX, first.y - ballY);
    final bool isLowShortNear =
        firstDistance < FlightDotSettings.debrisNearBallPixels &&
        rise < FlightDotSettings.debrisMaximumRisePixels &&
        length <= FlightDotSettings.debrisMaximumLength;
    // 갈색: 앞쪽 검출 중 2개 이상
    final int brownVotes = points
        .take(FlightDotSettings.debrisBrownCheckedPoints)
        .where(
          (LinkedFlightDot point) =>
              point.dot.brownness > FlightDotSettings.debrisBrownness,
        )
        .length;
    // 발사 직후 급정지 = 공 아님 (모자·클럽 등 느린 물체에 첫 검출이 붙은 경우)
    final double launchSpeed =
        firstDistance / math.max(points.first.frameIndex - impactFrame, 1);
    final double nextSpeed = length >= 2
        ? _distance(points[1].dot.x - first.x, points[1].dot.y - first.y) /
              (points[1].frameIndex - points.first.frameIndex)
        : 0;
    final bool isLaunchInconsistent =
        nextSpeed < FlightDotSettings.minimumLaunchSpeedKeepRatio * launchSpeed;
    final bool isDebris =
        isLowShortNear ||
        brownVotes >= FlightDotSettings.debrisBrownVotes ||
        isLaunchInconsistent;
    final double score =
        length *
            math.max(0, 1 - FlightDotSettings.roughnessWeight * roughness) +
        FlightDotSettings.riseBonusPer100Pixels *
            rise.clamp(0, FlightDotSettings.riseBonusCapPixels) /
            100 -
        (isDebris ? FlightDotSettings.debrisPenalty : 0);
    return (score, isDebris);
  }

  /// 경로 거칠기: 연속 검출 간 속도 방향 변화(rad) 평균 + 속도 크기 로그비 절댓값 평균 (매끄러운 공 ~0.1~0.3)
  static double measureRoughness(List<LinkedFlightDot> points) {
    final List<(double, double)> velocities = <(double, double)>[
      for (int index = 1; index < points.length; index++)
        (
          (points[index].dot.x - points[index - 1].dot.x) /
              (points[index].frameIndex - points[index - 1].frameIndex),
          (points[index].dot.y - points[index - 1].dot.y) /
              (points[index].frameIndex - points[index - 1].frameIndex),
        ),
    ];
    double directionTotal = 0, speedTotal = 0;
    int count = 0;
    for (int index = 1; index < velocities.length; index++) {
      final (double previousX, double previousY) = velocities[index - 1];
      final (double currentX, double currentY) = velocities[index];
      final double previousSpeed = _distance(previousX, previousY);
      final double currentSpeed = _distance(currentX, currentY);
      if (math.min(previousSpeed, currentSpeed) <
          FlightDotSettings.minimumStepForDirectionPixels) {
        continue;
      }
      final double angle =
          math.atan2(currentY, currentX) - math.atan2(previousY, previousX);
      directionTotal += ((angle + math.pi) % (2 * math.pi) - math.pi).abs();
      speedTotal += math.log(currentSpeed / previousSpeed).abs();
      count++;
    }
    return count == 0 ? 1.0 : (directionTotal + speedTotal) / count;
  }

  /// 같은 경로 판별용 (프레임, 반올림 위치) 나열
  static String _signature(List<LinkedFlightDot> points) => points
      .map(
        (LinkedFlightDot point) =>
            '${point.frameIndex}:${point.dot.x.round()}:${point.dot.y.round()}',
      )
      .join(',');

  static double _distance(double dx, double dy) => math.sqrt(dx * dx + dy * dy);
}
