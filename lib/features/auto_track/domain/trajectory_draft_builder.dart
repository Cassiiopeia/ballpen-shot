import 'ball_flight_simulator.dart';
import 'impact_candidate.dart';
import 'launch_motion_fitter.dart';

/// 궤적 초안: 발사 운동 > 물리 비행 적분 > 화면 투영 > 점 7개(시작, 상승 2, 정점, 하강 2, 낙하)
/// 화면을 벗어나거나 영상 길이를 넘으면 그 직전에서 끝냄
abstract final class TrajectoryDraftBuilder {
  // 백스핀 양력 계수 가정
  static const double assumedLiftCoefficient = 0.15;
  // 물리 계산에 쓰는 발사 속도 상한 (m/s)
  static const double maximumBallSpeedMetersPerSecond = 90;
  // 상승 구간 점 위치 (정점까지의 표본 비율, 초반이 빨라 앞쪽에 둠)
  static const List<double> risingFractions = <double>[0, 0.08, 0.3];
  // 하강 구간 점 위치 (정점에서 낙하까지의 표본 비율)
  static const List<double> fallingFractions = <double>[0.4, 0.75, 1];
  // 초안으로 인정할 최소 점 수
  static const int minimumDraftPointCount = 2;

  /// timeScale: 재생 시간 / 실제 시간 (슬로모션 배율, 보통 1)
  static List<TimedScreenPoint> build({
    required LaunchMotion motion,
    required int frameWidth,
    required int frameHeight,
    required double videoDurationSeconds,
    double timeScale = 1,
  }) {
    final double speedLimitRatio =
        maximumBallSpeedMetersPerSecond /
        (motion.speedMetersPerSecond * timeScale).clamp(1e-9, double.infinity);
    final double velocityScale =
        timeScale * (speedLimitRatio < 1 ? speedLimitRatio : 1);
    final List<FlightSample> samples = BallFlightSimulator.simulate(
      startPosition: motion.startPosition,
      startVelocity: (
        right: motion.velocity.right * velocityScale,
        up: motion.velocity.up * velocityScale,
        forward: motion.velocity.forward * velocityScale,
      ),
      liftCoefficient: assumedLiftCoefficient,
    );
    TimedScreenPoint project(int sampleIndex) {
      final FlightSample sample = samples[sampleIndex];
      final double scale = motion.focalLengthPixels / sample.position.forward;
      return (
        timeSeconds:
            motion.startTimeSeconds + sample.elapsedSeconds * timeScale,
        x: (frameWidth / 2 + sample.position.right * scale) / frameWidth,
        y: (frameHeight / 2 - sample.position.up * scale) / frameHeight,
      );
    }

    bool isVisible(TimedScreenPoint point) =>
        point.x >= 0 &&
        point.x <= 1 &&
        point.y >= 0 &&
        point.y <= 1 &&
        point.timeSeconds <= videoDurationSeconds;

    int apexIndex = 0;
    double apexY = double.infinity;
    for (int sampleIndex = 0; sampleIndex < samples.length; sampleIndex++) {
      final double screenY = project(sampleIndex).y;
      if (screenY < apexY) {
        apexY = screenY;
        apexIndex = sampleIndex;
      }
    }
    final int lastIndex = samples.length - 1;
    final Set<int> keyIndices = <int>{
      for (final double fraction in risingFractions)
        (apexIndex * fraction).floor(),
      apexIndex,
      for (final double fraction in fallingFractions)
        apexIndex + ((lastIndex - apexIndex) * fraction).floor(),
    };
    final List<TimedScreenPoint> draft = <TimedScreenPoint>[];
    int previousIndex = 0;
    for (final int keyIndex in keyIndices) {
      final TimedScreenPoint keyPoint = project(keyIndex);
      if (isVisible(keyPoint)) {
        draft.add(keyPoint);
        previousIndex = keyIndex;
        continue;
      }
      // 보이는 마지막 표본을 끝점으로
      int lastVisibleIndex = previousIndex;
      for (
        int sampleIndex = previousIndex + 1;
        sampleIndex < keyIndex;
        sampleIndex++
      ) {
        if (!isVisible(project(sampleIndex))) break;
        lastVisibleIndex = sampleIndex;
      }
      if (lastVisibleIndex > previousIndex) {
        draft.add(project(lastVisibleIndex));
      }
      break;
    }
    return draft.length < minimumDraftPointCount
        ? const <TimedScreenPoint>[]
        : draft;
  }
}
