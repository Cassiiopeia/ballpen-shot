import 'dart:math' as math;

import 'ball_flight_simulator.dart';
import 'projective_parabola.dart';

/// 원근 비행 (#249): 3D 발사 조건 + 고정 핀홀 카메라 > 시각별 화면 위치·카메라 거리, 정점·착지
/// 카메라 좌표: 정지 공 (X0, 0, Z0), 카메라 (0, 높이, 0). Z0 = 초점거리 x 카메라 높이 / (공 y - 지평선 y)
/// 화면: x = 폭/2 + f·X/Z, y = 지평선 + f·(카메라 높이 - 높이)/Z (지면 착지 = 높이 0으로 돌아온 시각)
class PerspectiveFlight {
  PerspectiveFlight({
    required this.ballPoint,
    required this.launchTimeSeconds,
    required this.speedMetersPerSecond,
    required this.elevationRadians,
    required this.headingRadians,
    required this.backspinRpm,
    required this.sideLiftRatio,
    required this.horizonY,
    required this.focalLengthPixels,
    required this.cameraHeightMeters,
    required this.frameWidth,
    this.stepSeconds = defaultStepSeconds,
    double flightSecondsLimit = BallFlightSimulator.maximumFlightSeconds,
  }) : _samples = BallFlightSimulator.simulate(
         startPosition: (right: 0, up: 0, forward: 0),
         startVelocity: (
           right:
               speedMetersPerSecond *
               math.cos(elevationRadians) *
               math.sin(headingRadians),
           up: speedMetersPerSecond * math.sin(elevationRadians),
           forward:
               speedMetersPerSecond *
               math.cos(elevationRadians) *
               math.cos(headingRadians),
         ),
         backspinRpm: backspinRpm,
         sideLiftRatio: sideLiftRatio,
         integrationStepSeconds: stepSeconds,
         flightSecondsLimit: flightSecondsLimit,
       );

  // 최종 궤적 적분 간격 (초)
  static const double defaultStepSeconds = 0.005;

  // 임팩트 시각의 정지 공 (픽셀)
  final TimedPixelPoint ballPoint;
  final double launchTimeSeconds;
  final double speedMetersPerSecond;
  final double elevationRadians;
  final double headingRadians;
  final double backspinRpm;
  final double sideLiftRatio;
  // 지평선 화면 y (픽셀, 정지 공보다 위)
  final double horizonY;
  final double focalLengthPixels;
  final double cameraHeightMeters;
  final double frameWidth;
  final double stepSeconds;
  // 발사 지점 기준 비행 표본 (오른쪽, 위, 앞. m)
  final List<FlightSample> _samples;

  // 카메라에서 정지 공까지 앞쪽 거리 (m)
  double get _startDepthMeters =>
      focalLengthPixels * cameraHeightMeters / (ballPoint.y - horizonY);

  // 카메라 광축에서 정지 공까지 오른쪽 거리 (m)
  double get _startRightMeters =>
      (ballPoint.x - frameWidth / 2) * _startDepthMeters / focalLengthPixels;

  /// 지면 높이로 돌아온 시각 (적분이 착지 전에 끝났으면 마지막 표본 시각)
  double get landingTimeSeconds =>
      launchTimeSeconds + _samples.last.elapsedSeconds;

  /// 적분이 지면 착지까지 닿았는지
  bool get hasLanded => _samples.length > 1 && _samples.last.position.up <= 0;

  // 캐리 (m, 발사 지점에서 착지까지 수평 거리), 정점 높이 (m)
  double get carryMeters {
    final SpaceVector last = _samples.last.position;
    return math.sqrt(last.right * last.right + last.forward * last.forward);
  }

  double get apexHeightMeters =>
      _samples.fold(0, (double highest, FlightSample sample) {
        return math.max(highest, sample.position.up);
      });

  /// 시각 > 화면 위치 (픽셀, 표본 사이 선형 보간). 발사 전·마지막 표본 뒤면 null
  ({double x, double y})? positionAt(double timeSeconds) {
    final SpaceVector? position = _spaceAt(timeSeconds);
    if (position == null) return null;
    final double depth = _startDepthMeters + position.forward;
    if (depth <= 0) return null;
    return (
      x:
          frameWidth / 2 +
          focalLengthPixels * (_startRightMeters + position.right) / depth,
      y:
          horizonY +
          focalLengthPixels * (cameraHeightMeters - position.up) / depth,
    );
  }

  /// 시각 > 카메라에서 공까지 거리 (m, 선 굵기 원근용). 범위 밖이면 null
  double? cameraDistanceAt(double timeSeconds) {
    final SpaceVector? position = _spaceAt(timeSeconds);
    if (position == null) return null;
    final double right = _startRightMeters + position.right;
    final double up = position.up - cameraHeightMeters;
    final double forward = _startDepthMeters + position.forward;
    return math.sqrt(right * right + up * up + forward * forward);
  }

  /// 같은 비행을 다른 픽셀 척도로 (scale배 해상도)
  PerspectiveFlight rescaled(double scale) => PerspectiveFlight(
    ballPoint: (
      timeSeconds: ballPoint.timeSeconds,
      x: ballPoint.x * scale,
      y: ballPoint.y * scale,
    ),
    launchTimeSeconds: launchTimeSeconds,
    speedMetersPerSecond: speedMetersPerSecond,
    elevationRadians: elevationRadians,
    headingRadians: headingRadians,
    backspinRpm: backspinRpm,
    sideLiftRatio: sideLiftRatio,
    horizonY: horizonY * scale,
    focalLengthPixels: focalLengthPixels * scale,
    cameraHeightMeters: cameraHeightMeters,
    frameWidth: frameWidth * scale,
    stepSeconds: stepSeconds,
  );

  SpaceVector? _spaceAt(double timeSeconds) {
    final double elapsedSeconds = timeSeconds - launchTimeSeconds;
    if (elapsedSeconds < 0) return null;
    final double sampleIndex = elapsedSeconds / stepSeconds;
    final int lowerIndex = sampleIndex.floor();
    if (lowerIndex >= _samples.length - 1) {
      return lowerIndex == _samples.length - 1 &&
              sampleIndex - lowerIndex < 1e-9
          ? _samples.last.position
          : null;
    }
    final double fraction = sampleIndex - lowerIndex;
    final SpaceVector lower = _samples[lowerIndex].position;
    final SpaceVector upper = _samples[lowerIndex + 1].position;
    return (
      right: lower.right + (upper.right - lower.right) * fraction,
      up: lower.up + (upper.up - lower.up) * fraction,
      forward: lower.forward + (upper.forward - lower.forward) * fraction,
    );
  }
}
