import 'ball_flight_simulator.dart';
import 'impact_candidate.dart';
import 'launch_condition_estimator.dart';
import 'launch_motion_fitter.dart';

/// 비행 표본 > 화면 좌표: 표본 투영, 화면 안·그릴 수 있는 범위 판정, 정점·끝점 표본 찾기, 시각별 물리 위치 조회
class FlightProjector {
  // 화면 밖 점 허용 한계 (정규화 좌표, 화면 크기 배수): 넘으면 카메라 가까이 찌그러진 투영이라 거기서 끝냄
  static const double maximumOffscreenExtent = 8;

  FlightProjector({
    required this.motion,
    required this.condition,
    required this.frameWidth,
    required this.frameHeight,
    required this.videoDurationSeconds,
    required this.timeScale,
  }) : _samples = BallFlightSimulator.simulate(
         startPosition: motion.startPosition,
         startVelocity: condition.velocity,
         backspinRpm: condition.backspinRpm,
       );

  final LaunchMotion motion;
  final LaunchCondition condition;
  final int frameWidth;
  final int frameHeight;
  final double videoDurationSeconds;
  final double timeScale;
  final List<FlightSample> _samples;

  int get sampleCount => _samples.length;

  TimedScreenPoint project(int sampleIndex) {
    final FlightSample sample = _samples[sampleIndex];
    final double scale = motion.focalLengthPixels / sample.position.forward;
    return (
      timeSeconds: motion.startTimeSeconds + sample.elapsedSeconds * timeScale,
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

  /// 화면 밖이어도 그릴 수 있는 점: 유한하고 화면 크기 배수 한계 안
  bool isDrawable(TimedScreenPoint point) =>
      point.x.isFinite &&
      point.y.isFinite &&
      point.x.abs() <= maximumOffscreenExtent &&
      point.y.abs() <= maximumOffscreenExtent;

  /// 해당 시각 뒤 첫 표본 번호 (끝까지 없으면 마지막 표본)
  int findFirstSampleAfter(double timeSeconds) {
    int sampleIndex = 0;
    while (sampleIndex < _samples.length - 1 &&
        project(sampleIndex).timeSeconds <= timeSeconds) {
      sampleIndex++;
    }
    return sampleIndex;
  }

  /// 시작 표본부터 화면 y가 가장 작은(가장 높은) 표본 번호
  int findApexSampleIndex(int firstSampleIndex) {
    int apexIndex = firstSampleIndex;
    double apexY = double.infinity;
    for (
      int sampleIndex = firstSampleIndex;
      sampleIndex < _samples.length;
      sampleIndex++
    ) {
      final double screenY = project(sampleIndex).y;
      if (screenY < apexY) {
        apexY = screenY;
        apexIndex = sampleIndex;
      }
    }
    return apexIndex;
  }

  /// 이전 표본 다음부터 목표 표본 전까지 계속 그릴 수 있는 마지막 표본 번호
  int findLastDrawableSampleIndex(int previousIndex, int keyIndex) {
    int lastDrawableIndex = previousIndex;
    for (
      int sampleIndex = previousIndex + 1;
      sampleIndex < keyIndex;
      sampleIndex++
    ) {
      if (!isDrawable(project(sampleIndex))) break;
      lastDrawableIndex = sampleIndex;
    }
    return lastDrawableIndex;
  }

  /// 해당 시각의 물리 모델 위치 (화면 밖도 포함, 시작 전·착지 뒤면 null)
  TimedScreenPoint? projectAtTime(double timeSeconds) {
    final double elapsedSeconds =
        (timeSeconds - motion.startTimeSeconds) / timeScale;
    if (elapsedSeconds < 0) return null;
    final int sampleIndex = (elapsedSeconds / BallFlightSimulator.stepSeconds)
        .round();
    if (sampleIndex >= _samples.length) return null;
    final TimedScreenPoint point = project(sampleIndex);
    return (timeSeconds: timeSeconds, x: point.x, y: point.y);
  }

  /// 해당 시각의 물리 모델 위치 (표본 간격 기준 가장 가까운 표본, 범위 밖·화면 밖이면 null)
  TimedScreenPoint? physicsPointAt(double timeSeconds) {
    final double elapsedSeconds =
        (timeSeconds - motion.startTimeSeconds) / timeScale;
    if (elapsedSeconds < 0) return null;
    final int sampleIndex = (elapsedSeconds / BallFlightSimulator.stepSeconds)
        .round();
    if (sampleIndex >= _samples.length) return null;
    final TimedScreenPoint point = project(sampleIndex);
    return isVisible(point)
        ? (timeSeconds: timeSeconds, x: point.x, y: point.y)
        : null;
  }
}
