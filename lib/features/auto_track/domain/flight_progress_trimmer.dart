import 'dart:math' as math;

import 'flight_continuation_predictor.dart';
import 'flight_dot_settings.dart';
import 'flight_dot_types.dart';
import 'flight_track_selector.dart';

/// 비행 경로 앞부분만 남김 (원본 규칙: F/flight_gt_auto/tools/confirm_rule.py 규칙 5 단조 진행·6 연속, 흔들림·가로 바뀜 허용은 정답 측정으로 조정)
/// 조건 2개: 단조 진행(가로 바뀜 허용 횟수까지, 세로는 상승 > 하강 한 번), 빈 칸 상한. 어긋난 점부터 뒤는 버림 (공 소실 뒤 잡음·흙 조각 고리 연결)
/// 빈 칸이 상한을 넘어도 앞 점들의 등가속 외삽 위치에 다시 나타난 점은 이어짐으로 봄 (#227, 정점·하강에서 숲 앞 공을 잠깐 놓침)
abstract final class FlightProgressTrimmer {
  // 기준점에서 이만큼 움직여야 방향으로 셈 (px, 기준 좌표): 곧게 멀어지는 공의 가로 흔들림 3~6px 무시
  static const double directionJitterPixels = 6;
  // 가로 방향 바뀜 허용 횟수: 휘는 공(드로우·페이드) 한 번 꺾임
  static const int maximumHorizontalReversals = 1;
  // 세로 방향 바뀜 허용 횟수: 정점 한 번 (상승 > 하강)
  static const int maximumVerticalReversals = 1;
  // 검출 사이 빈 순번 상한 (30fps 순번): 넘으면 공을 놓친 뒤 다른 점에 이어 붙은 끝 꺾임
  static const int maximumGapSamples = 4;
  // 외삽 위치로 이어 줄 수 있는 빈 순번 상한: 연결 단계 연속 놓침 상한과 같음
  static const int maximumBridgedGapSamples =
      FlightDotSettings.maximumConsecutiveMisses;

  /// 선택 경로 > 단조 진행·연속 앞부분만 남긴 경로 (점수·디봇 판정은 그대로)
  static SelectedFlightTrack trim(SelectedFlightTrack track) => (
    points: track.points.sublist(
      0,
      math.min(
        countMonotonicPrefix(track.points),
        countContinuousPrefix(track.points),
      ),
    ),
    score: track.score,
    isDebris: track.isDebris,
    isTerminated: track.isTerminated,
  );

  /// 첫 점부터 빈 칸 상한 안으로(또는 외삽 위치로) 이어진 점 수
  static int countContinuousPrefix(List<LinkedFlightDot> points) {
    for (int index = 1; index < points.length; index++) {
      final int gapSamples =
          points[index].frameIndex - points[index - 1].frameIndex - 1;
      if (gapSamples > maximumGapSamples &&
          !_isBridgedGap(points, index, gapSamples)) {
        return index;
      }
    }
    return points.length;
  }

  /// 긴 빈 칸 뒤 index 점이 앞 점들 2차 외삽 위치 문 안에 있는지 (문 = 연결 단계 기본 반경 + 예상 이동 비례)
  static bool _isBridgedGap(
    List<LinkedFlightDot> points,
    int index,
    int gapSamples,
  ) {
    if (gapSamples > maximumBridgedGapSamples) return false;
    final LinkedFlightDot previous = points[index - 1];
    final LinkedFlightDot current = points[index];
    final ({double x, double y})? predicted =
        FlightContinuationPredictor.predictAt(<FlightFramePoint>[
          for (final LinkedFlightDot point in points.sublist(
            math.max(0, index - FlightContinuationPredictor.fitPointCount),
            index,
          ))
            (frame: point.frameIndex, x: point.dot.x, y: point.dot.y),
        ], current.frameIndex);
    if (predicted == null) return false;
    final double expectedStep = _lengthOf(
      predicted.x - previous.dot.x,
      predicted.y - previous.dot.y,
    );
    final double gateRadius =
        FlightDotSettings.gateBasePixels +
        FlightDotSettings.gateSpeedRatio * expectedStep;
    return _lengthOf(
          current.dot.x - predicted.x,
          current.dot.y - predicted.y,
        ) <=
        gateRadius;
  }

  static double _lengthOf(double x, double y) => math.sqrt(x * x + y * y);

  /// 단조 진행을 지키는 앞쪽 점 수 (가로·세로 축마다 기준점에서 흔들림 이상 움직일 때만 방향 기록)
  static int countMonotonicPrefix(List<LinkedFlightDot> points) {
    if (points.isEmpty) return 0;
    double horizontalAnchor = points.first.dot.x;
    double verticalAnchor = points.first.dot.y;
    int? horizontalSign, verticalSign, firstVerticalSign;
    int horizontalReversals = 0, verticalReversals = 0;
    for (int index = 1; index < points.length; index++) {
      final FlightDot dot = points[index].dot;
      // 가로 이동 방향 (바뀜 횟수)
      final double horizontalShift = dot.x - horizontalAnchor;
      if (horizontalShift.abs() >= directionJitterPixels) {
        final int sign = horizontalShift.sign.toInt();
        if (horizontalSign != null && sign != horizontalSign) {
          horizontalReversals++;
        }
        horizontalSign = sign;
        horizontalAnchor = dot.x;
      }
      // 세로 이동 방향 (화면 y 감소 = 상승, 첫 방향·바뀜 횟수)
      final double verticalShift = dot.y - verticalAnchor;
      if (verticalShift.abs() >= directionJitterPixels) {
        final int sign = verticalShift.sign.toInt();
        firstVerticalSign ??= sign;
        if (verticalSign != null && sign != verticalSign) verticalReversals++;
        verticalSign = sign;
        verticalAnchor = dot.y;
      }
      final bool isVerticalValid =
          firstVerticalSign == null ||
          (firstVerticalSign < 0 &&
              verticalReversals <= maximumVerticalReversals);
      if (horizontalReversals > maximumHorizontalReversals ||
          !isVerticalValid) {
        return index;
      }
    }
    return points.length;
  }
}
