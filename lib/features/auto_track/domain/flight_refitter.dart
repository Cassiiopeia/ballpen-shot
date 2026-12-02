import 'dart:math' as math;

import 'flight_projector.dart';
import 'impact_candidate.dart';
import 'launch_condition_estimator.dart';
import 'launch_motion_fitter.dart';
import 'simplex_minimizer.dart';

/// 다시 맞춘 비행: 발사 조건, 점별 오차(픽셀, 입력 점 순서)
class FlightRefit {
  const FlightRefit({required this.condition, required this.errorPixels});

  final LaunchCondition condition;
  final List<double> errorPixels;
}

/// 비행 다시 맞추기: 추적된 모든 점 > 3D 발사 속도·발사각·좌우 방향 > 화면 투영 오차 최소
/// 시작 위치·시각·백스핀은 처음 추정 그대로, 처음 추정에서 출발해 처음보다 나빠지지 않음
/// 어긋난 점(오검출)이 맞춤을 끌지 않게 점별 비용 상한을 둠
abstract final class FlightRefitter {
  // 변수 범위: 속도(m/s), 발사각(라디안), 좌우 방향(라디안, 앞쪽 기준 +-90도)
  static const double minimumSpeed = 8;
  static const double maximumSpeed = 95;
  static const double minimumElevationRadians = 0.05;
  static const double maximumElevationRadians = 0.9;
  static const double maximumHeadingRadians = 1.5;
  // 탐색 첫 보폭: 속도(m/s), 각도(라디안)
  static const double initialSpeedStep = 3;
  static const double initialAngleStep = 0.04;
  // 점별 비용 상한 (공 지름 배수): 이보다 어긋난 점은 같은 비용으로 취급
  static const double costCapDiameters = 3;
  // 범위 밖 변수 벌점 (범위 초과량당)
  static const double rangePenalty = 1e4;

  /// 점이 모자라거나 맞출 수 없으면 null. points: 추적된 점 (시간순, 정규화 좌표)
  static FlightRefit? fit({
    required LaunchMotion motion,
    required LaunchCondition condition,
    required List<TimedScreenPoint> points,
    required int frameWidth,
    required int frameHeight,
    required double ballDiameterPixels,
    required double videoDurationSeconds,
    required double timeScale,
  }) {
    if (points.length < 3 || ballDiameterPixels <= 0) return null;
    final List<double> startVariables = <double>[
      condition.speedMetersPerSecond,
      condition.elevationDegrees * math.pi / 180,
      math.atan2(condition.velocity.right, condition.velocity.forward),
    ];
    final double costCap = math
        .pow(costCapDiameters * ballDiameterPixels, 2)
        .toDouble();
    LaunchCondition toCondition(List<double> variables) =>
        _toCondition(condition, variables);
    List<double> measureErrors(List<double> variables) {
      final FlightProjector projector = FlightProjector(
        motion: motion,
        condition: toCondition(variables),
        frameWidth: frameWidth,
        frameHeight: frameHeight,
        videoDurationSeconds: videoDurationSeconds,
        timeScale: timeScale,
      );
      return <double>[
        for (final TimedScreenPoint point in points)
          _measureErrorPixels(projector, point, frameWidth, frameHeight),
      ];
    }

    double computeCost(List<double> variables) {
      double cost = _computeRangeViolation(variables) * rangePenalty;
      for (final double errorPixels in measureErrors(_clamp(variables))) {
        cost += math.min(errorPixels * errorPixels, costCap);
      }
      return cost;
    }

    final MinimizationResult best = SimplexMinimizer.minimize(
      startVariables: startVariables,
      initialSteps: const <double>[
        initialSpeedStep,
        initialAngleStep,
        initialAngleStep,
      ],
      computeCost: computeCost,
    );
    final List<double> bestVariables = _clamp(best.variables);
    return FlightRefit(
      condition: toCondition(bestVariables),
      errorPixels: measureErrors(bestVariables),
    );
  }

  /// 변수(속도, 발사각, 좌우 방향) > 발사 조건 (백스핀·클럽 구간은 그대로)
  static LaunchCondition _toCondition(
    LaunchCondition base,
    List<double> variables,
  ) {
    final double speed = variables[0];
    final double elevation = variables[1];
    final double heading = variables[2];
    final double horizontalSpeed = speed * math.cos(elevation);
    return LaunchCondition(
      velocity: (
        right: horizontalSpeed * math.sin(heading),
        up: speed * math.sin(elevation),
        forward: horizontalSpeed * math.cos(heading),
      ),
      backspinRpm: base.backspinRpm,
      clubCategory: base.clubCategory,
      speedMetersPerSecond: speed,
      elevationDegrees: elevation * 180 / math.pi,
    );
  }

  /// 해당 시각 물리 위치와 관측 점의 거리 (픽셀). 시작 전·착지 뒤면 비용 상한 이상의 큰 값
  static double _measureErrorPixels(
    FlightProjector projector,
    TimedScreenPoint observed,
    int frameWidth,
    int frameHeight,
  ) {
    final TimedScreenPoint? projected = projector.projectAtTime(
      observed.timeSeconds,
    );
    if (projected == null || !projected.x.isFinite || !projected.y.isFinite) {
      return double.maxFinite / 1e6;
    }
    final double deltaX = (projected.x - observed.x) * frameWidth;
    final double deltaY = (projected.y - observed.y) * frameHeight;
    return math.sqrt(deltaX * deltaX + deltaY * deltaY);
  }

  static List<double> _clamp(List<double> variables) => <double>[
    variables[0].clamp(minimumSpeed, maximumSpeed),
    variables[1].clamp(minimumElevationRadians, maximumElevationRadians),
    variables[2].clamp(-maximumHeadingRadians, maximumHeadingRadians),
  ];

  /// 변수가 범위를 벗어난 양의 합 (범위 안이면 0)
  static double _computeRangeViolation(List<double> variables) {
    final List<double> clamped = _clamp(variables);
    double violation = 0;
    for (int index = 0; index < variables.length; index++) {
      violation += (variables[index] - clamped[index]).abs();
    }
    return violation;
  }
}
