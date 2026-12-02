import 'dart:math' as math;

import 'ball_flight_simulator.dart';
import 'launch_track_linker.dart';
import 'rest_ball.dart';

/// 발사 운동: 원근 운동식 맞춤 결과와 추정한 3D 발사 위치·속도
class LaunchMotion {
  const LaunchMotion({
    required this.startTimeSeconds,
    required this.initialScreenSpeed,
    required this.depthRate,
    required this.fitErrorPixels,
    required this.focalLengthPixels,
    required this.startPosition,
    required this.velocity,
  });

  // 맞춤으로 구한 임팩트 시각 (초)
  final double startTimeSeconds;
  // 화면 초기 속도 (픽셀/초)
  final double initialScreenSpeed;
  // 깊이 방향으로 멀어지는 비율 (1/초)
  final double depthRate;
  final double fitErrorPixels;
  final double focalLengthPixels;
  final SpaceVector startPosition;
  final SpaceVector velocity;

  double get speedMetersPerSecond => math.sqrt(
    velocity.right * velocity.right +
        velocity.up * velocity.up +
        velocity.forward * velocity.forward,
  );
}

/// 발사 운동 맞춤: 궤적 점 > 원근 운동식 거리 = 속도*시간 / (1 + 비율*시간) > 3D 발사 속도
/// 가정 3개: 카메라 수평, 화면 중심이 광축, 휴대폰 기본 화각
abstract final class LaunchMotionFitter {
  // 초점거리 가정: 화면 짧은 변 대비 배수
  static const double assumedFocalLengthPerShortSide = 1.3;
  // 임팩트 시각 탐색 범위 (임팩트 프레임 시각 기준, 프레임 단위)와 격자 수
  static const double searchStartFrames = -1.2;
  static const double searchEndFrames = 0.4;
  static const int searchStepCount = 17;
  // 임팩트 시각을 탐색할 최소 점 수 (그 미만이면 프레임 중간으로 고정)
  static const int minimumPointCountForTimeSearch = 4;
  static const double fixedStartFrames = -0.5;
  // 첫 점까지 최소 경과 (프레임 단위)
  static const double minimumElapsedFrames = 0.05;

  /// 점 2개 미만이거나 맞출 수 없으면 null
  static LaunchMotion? fit({
    required List<LaunchTrackPoint> track,
    required double Function(int frameIndex) toTimeSeconds,
    required int impactFrameIndex,
    required RestBall restBall,
    required int frameWidth,
    required int frameHeight,
    required double frameSeconds,
  }) {
    if (track.length < 2) return null;
    final List<double> times = <double>[
      for (final LaunchTrackPoint point in track)
        toTimeSeconds(point.frameIndex),
    ];
    final _BestFit? best = _findBestFit(
      track,
      times,
      _listStartCandidates(
        track.length,
        toTimeSeconds(impactFrameIndex),
        frameSeconds,
      ),
      frameSeconds,
    );
    if (best == null) return null;
    return _toLaunchMotion(best, track.last, restBall, frameWidth, frameHeight);
  }

  /// 임팩트 시각 후보: 점이 충분하면 탐색 범위를 격자로, 아니면 프레임 중간 하나
  static List<double> _listStartCandidates(
    int trackLength,
    double impactFrameTime,
    double frameSeconds,
  ) => trackLength >= minimumPointCountForTimeSearch
      ? <double>[
          for (int step = 0; step < searchStepCount; step++)
            impactFrameTime +
                frameSeconds *
                    (searchStartFrames +
                        (searchEndFrames - searchStartFrames) *
                            step /
                            (searchStepCount - 1)),
        ]
      : <double>[impactFrameTime + fixedStartFrames * frameSeconds];

  /// 임팩트 시각 후보 중 맞춤 오차가 가장 작은 것 (모두 실패하면 null)
  static _BestFit? _findBestFit(
    List<LaunchTrackPoint> track,
    List<double> times,
    List<double> startCandidates,
    double frameSeconds,
  ) {
    _BestFit? best;
    for (final double startTime in startCandidates) {
      final ({double speed, double depthRate, double error})? solved = _solve(
        track,
        times,
        startTime,
        frameSeconds,
      );
      if (solved != null && (best == null || solved.error < best.error)) {
        best = (
          startTime: startTime,
          speed: solved.speed,
          depthRate: solved.depthRate,
          error: solved.error,
        );
      }
    }
    return best;
  }

  /// 맞춤 결과 > 3D 발사 위치·속도 (공 지름으로 거리, 마지막 점 방향으로 속도 방향)
  static LaunchMotion _toLaunchMotion(
    _BestFit best,
    LaunchTrackPoint lastPoint,
    RestBall restBall,
    int frameWidth,
    int frameHeight,
  ) {
    final double directionLength = math.sqrt(
      math.pow(lastPoint.centerX - restBall.centerX, 2) +
          math.pow(lastPoint.centerY - restBall.centerY, 2),
    );
    final double directionX =
        (lastPoint.centerX - restBall.centerX) / directionLength;
    final double directionY =
        (lastPoint.centerY - restBall.centerY) / directionLength;
    final double focalLength =
        assumedFocalLengthPerShortSide * math.min(frameWidth, frameHeight);
    // 공 지름(픽셀) > 카메라에서 공까지 거리
    final double depth =
        focalLength *
        2 *
        BallFlightSimulator.ballRadiusMeters /
        restBall.diameter;
    final double side =
        (restBall.centerX - frameWidth / 2) * depth / focalLength;
    final double height =
        -(restBall.centerY - frameHeight / 2) * depth / focalLength;
    return LaunchMotion(
      startTimeSeconds: best.startTime,
      initialScreenSpeed: best.speed,
      depthRate: best.depthRate,
      fitErrorPixels: best.error,
      focalLengthPixels: focalLength,
      startPosition: (right: side, up: height, forward: depth),
      velocity: (
        right:
            best.speed * directionX * depth / focalLength +
            side * best.depthRate,
        up:
            -best.speed * directionY * depth / focalLength +
            height * best.depthRate,
        forward: best.depthRate * depth,
      ),
    );
  }

  /// 임팩트 시각 하나에 대한 최소제곱: 거리 = 속도*경과 - 비율*(거리*경과)
  static ({double speed, double depthRate, double error})? _solve(
    List<LaunchTrackPoint> track,
    List<double> times,
    double startTime,
    double frameSeconds,
  ) {
    double sumElapsedSquared = 0;
    double sumElapsedProduct = 0;
    double sumProductSquared = 0;
    double sumElapsedDistance = 0;
    double sumProductDistance = 0;
    for (int pointIndex = 0; pointIndex < track.length; pointIndex++) {
      final double elapsed = times[pointIndex] - startTime;
      if (elapsed <= minimumElapsedFrames * frameSeconds) return null;
      final double distance = track[pointIndex].alongDistance;
      final double product = -distance * elapsed;
      sumElapsedSquared += elapsed * elapsed;
      sumElapsedProduct += elapsed * product;
      sumProductSquared += product * product;
      sumElapsedDistance += elapsed * distance;
      sumProductDistance += product * distance;
    }
    final double determinant =
        sumElapsedSquared * sumProductSquared -
        sumElapsedProduct * sumElapsedProduct;
    double speed;
    double depthRate;
    if (determinant.abs() < 1e-12) {
      speed = sumElapsedDistance / sumElapsedSquared;
      depthRate = 0;
    } else {
      speed =
          (sumElapsedDistance * sumProductSquared -
              sumProductDistance * sumElapsedProduct) /
          determinant;
      depthRate =
          (sumElapsedSquared * sumProductDistance -
              sumElapsedProduct * sumElapsedDistance) /
          determinant;
    }
    // 가까워지는 해는 버리고 옆으로만 움직이는 해로 다시 맞춤
    if (depthRate < 0) {
      depthRate = 0;
      speed = sumElapsedDistance / sumElapsedSquared;
    }
    if (speed <= 0) return null;
    double errorSum = 0;
    for (int pointIndex = 0; pointIndex < track.length; pointIndex++) {
      final double elapsed = times[pointIndex] - startTime;
      errorSum +=
          (speed * elapsed / (1 + depthRate * elapsed) -
                  track[pointIndex].alongDistance)
              .abs();
    }
    return (speed: speed, depthRate: depthRate, error: errorSum / track.length);
  }
}

/// 최적 맞춤: 임팩트 시각, 화면 초기 속도, 깊이 비율, 평균 오차
typedef _BestFit = ({
  double startTime,
  double speed,
  double depthRate,
  double error,
});
