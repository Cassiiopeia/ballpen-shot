import 'dart:math' as math;

import 'flight_dot_types.dart';
import 'flight_track_selector.dart';
import 'impact_candidate.dart';
import 'launch_direction_prior.dart';

/// 비행 점 경로를 선으로 그려도 되는지: 틀린 선은 선 없음보다 나빠 확실한 경로만 채택
/// 조건 6개: 점 수, 검출 밀도, 초반 급정지 없음, 디봇 아님, 경로 점수, 발사 방향(위쪽 원뿔, 화면 후보 확정 판정과 같은 정규화 좌표)
abstract final class FlightTrackCheck {
  // 최소 점 수 (관측 점 3개 이상이면 선)
  static const int minimumPointCount = 3;
  // 최소 검출 밀도: 점 수 / 첫~끝 순번 수. 정답 38편: 공 아닌 경로(나무·구름 잡음 연결) 0.15~0.41, 공 0.55 이상 대부분
  static const double minimumDetectionDensity = 0.5;
  // 초반 급정지: 처음 이 걸음 수 안에서 한 걸음 속도가 직전의 이 비율 미만이면 정지 물체(팔·몸)에 붙은 경로
  // 느리지만 고른 칩샷은 통과 (속도 크기가 아니라 급감만 봄). 정면 촬영 jp_1127_094809: 12 > 1 px/프레임
  static const int earlyStepCount = 5;
  static const double minimumEarlyStepSpeedRatio = 0.2;
  // 최소 경로 점수 (FlightTrackSelector.evaluate: 매끄러운 검출 수 + 상승 가산)
  static const double minimumScore = 0;

  /// 기각 사유 (채택이면 null). 공 위치·점은 정규화 좌표, 점은 경로 순서 그대로
  static String? findRejection(
    SelectedFlightTrack track,
    List<TimedScreenPoint> points, {
    required double ballX,
    required double ballY,
  }) {
    if (points.length < minimumPointCount) return 'too few points';
    final int spanSamples =
        track.points.last.frameIndex - track.points.first.frameIndex + 1;
    if (track.points.length / spanSamples < minimumDetectionDensity) {
      return 'sparse detections';
    }
    if (hasEarlyStall(track.points)) return 'early stall';
    if (track.isDebris) return 'debris';
    if (track.score < minimumScore) return 'low score';
    return LaunchDirectionPrior.findViolationOfPoints(
      ballX: ballX,
      ballY: ballY,
      points: points,
    );
  }

  /// 처음 몇 걸음 안에 걸음 속도가 직전보다 급감하는지 (기준 좌표 px/순번)
  static bool hasEarlyStall(List<LinkedFlightDot> points) {
    double? previousSpeed;
    for (
      int index = 1;
      index < math.min(points.length, earlyStepCount + 1);
      index++
    ) {
      final LinkedFlightDot from = points[index - 1];
      final LinkedFlightDot to = points[index];
      final double speed =
          math.sqrt(
            math.pow(to.dot.x - from.dot.x, 2) +
                math.pow(to.dot.y - from.dot.y, 2),
          ) /
          (to.frameIndex - from.frameIndex);
      if (previousSpeed != null &&
          speed < minimumEarlyStepSpeedRatio * previousSpeed) {
        return true;
      }
      previousSpeed = speed;
    }
    return false;
  }
}
