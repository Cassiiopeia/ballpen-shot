import 'dart:math' as math;

import 'ball_flight_simulator.dart';
import 'bounded_least_squares_solver.dart';
import 'launch_motion_fitter.dart';
import 'perspective_flight.dart';
import 'projective_parabola.dart';

/// 원근 비행 맞춤 (#249): 관측 공 점 > 3D 탄도(중력·항력·백스핀 양력·옆 휨) + 고정 핀홀 카메라 투영
/// 변수 7개: 발사 속도, 발사각, 좌우 방향, 백스핀, 지평선 높이, 옆 휨 비, 발사 시각 차
/// 고정 2개: 초점거리(짧은 변 배수, 휴대폰 기본 화각), 카메라 높이. 풀이: 다중 시작 Levenberg-Marquardt
abstract final class PerspectiveFlightFitter {
  // 카메라 높이 가정 (m, 손에 들거나 삼각대에 세운 휴대폰)
  static const double cameraHeightMeters = 1.3;
  // 내부 척도: 짧은 변을 이 픽셀로 맞춤 (오차 상한·사전 조건이 분석 해상도와 무관하게)
  static const double canonicalShortSidePixels = 1080;
  // 맞춤 최소 점 수 (점마다 x·y 2개 식, 변수 7개): 멀어지며 작아져 일찍 사라지는 공도 맞춤 (#621)
  static const int minimumPointCount = 6;
  // 이 수 미만이면 맞춤은 완전 신뢰일 때만 꼬리에 씀 (점이 적을수록 우연히 맞기 쉬움)
  static const int reliablePointCount = 8;
  // 맞춤 중 적분 간격 (초): 최종 궤적은 PerspectiveFlight 기본 간격으로 다시 적분
  static const double fittingStepSeconds = 0.01;
  // 오차 완만화 폭 (짧은 변 비율): 이보다 크게 어긋난 점은 영향이 줄어듦 (soft L1)
  static const double softLossWidthPerShortSide = 0.015;
  static const int maximumIterationCount = 40;
  // 현실 범위: 캐리(m), 정점 높이(m)
  static const double minimumCarryMeters = 15;
  static const double maximumCarryMeters = 350;
  static const double minimumApexMeters = 2;
  static const double maximumApexMeters = 70;

  // 변수 순서: 속도(m/s), 발사각(rad), 좌우 방향(rad), 백스핀(rpm), 지평선(세로 비율), 옆 휨 비, 발사 시각 차(초)
  static const List<double> _lowerBounds = <double>[
    10, 0.05, -1.2, 1000, 0.1, -0.8, -0.1, //
  ];
  static const List<double> _upperBounds = <double>[
    90, 1.0, 1.2, 10000, 0.95, 0.8, 0.1, //
  ];
  // 변수 척도: 유한 차분 보폭·수렴 판정
  static const List<double> _variableScales = <double>[
    5, 0.05, 0.05, 800, 0.02, 0.05, 0.01, //
  ];
  static const BoundedLeastSquaresSolver _solver = BoundedLeastSquaresSolver(
    lowerBounds: _lowerBounds,
    upperBounds: _upperBounds,
    variableScales: _variableScales,
    maximumIterationCount: maximumIterationCount,
  );
  // 범위 끝 판정 대상 변수: 속도, 발사각, 옆 휨 비
  static const List<int> _pinCheckedVariableIndexes = <int>[0, 1, 5];
  // 다중 시작점: 속도 x 발사각 x 백스핀 (좌우 방향·옆 휨·시각 차 0, 지평선 화면 중앙)
  static const List<double> _startSpeeds = <double>[30, 45, 60, 75];
  static const List<double> _startElevations = <double>[0.15, 0.3, 0.45, 0.6];
  static const List<double> _startSpins = <double>[2500, 5500];
  // 사전 조건 (잔차 척도 = 내부 픽셀): 지평선 화면 중앙, 옆 휨 0, 발사 시각 = 임팩트 시각
  static const double _horizonPriorCenter = 0.5;
  static const double _horizonPriorWeight = 37.5;
  static const double _sideLiftPriorWeight = 10;
  static const double _launchShiftPriorWeight = 150;
  // 범위 끝에 붙은 맞춤을 다시 풀 화각 (짧은 변 배수: 넓은 화각, 망원 쪽)
  static const List<double> _fallbackFocalLengthsPerShortSide = <double>[
    1.0, 1.7, //
  ];
  // 관측점이 맞춤 변수 7개보다 많으면 실제 타구의 높이와 거리를 우선한다.
  static const int _sparsePointLimit = 7;
  // 비 사전 조건 가중: 범위 이탈 1(=비 1.0) 당 오차 픽셀
  static const double minimumApexCarryRatio = 0.08;
  static const double maximumApexCarryRatio = 0.16;
  static const double apexCarryPriorWeight = 1500;
  // 비 계산용 전체 비행 적분 간격 (초)
  static const double apexCarryStepSeconds = 0.03;
  // 지평선은 정지 공보다 이만큼 위 (내부 픽셀, 카메라 앞 지면이 보이는 조건)
  static const double _horizonMarginPixels = 5;

  /// ballPoint: 임팩트 시각의 정지 공 (발사 지점), points: 비행 관측 점 (시간순). 단위 = 분석 픽셀
  /// 기본 화각으로 맞춤 > 범위 끝에 붙으면 다른 화각으로 다시 맞춰 붙지 않은 것 중 비용 최소. 점이 minimumPoints 미만이면 null
  static PerspectiveFlight? fit({
    required TimedPixelPoint ballPoint,
    required List<TimedPixelPoint> points,
    required double frameWidth,
    required double frameHeight,
    double cameraHeight = cameraHeightMeters,
    int minimumPoints = minimumPointCount,
  }) {
    if (points.length < minimumPoints) return null;
    final double scale =
        canonicalShortSidePixels / math.min(frameWidth, frameHeight);
    _FitProblem problemWith(
      double focalLengthPerShortSide, {
      double apexCarryWeight = 0,
    }) => _FitProblem(
      apexCarryWeight: apexCarryWeight,
      ballPoint: _scalePoint(ballPoint, scale),
      points: <TimedPixelPoint>[
        for (final TimedPixelPoint point in points) _scalePoint(point, scale),
      ],
      frameWidth: frameWidth * scale,
      frameHeight: frameHeight * scale,
      focalLengthPerShortSide: focalLengthPerShortSide,
      cameraHeight: cameraHeight,
    );
    // 정점/캐리 비가 현실 밖이면 비 사전 조건을 더해 한 번 더 맞춤
    ({PerspectiveFlight flight, double cost}) solveFor(double focalLength) {
      final ({PerspectiveFlight flight, double cost}) plain = _fitProblem(
        problemWith(focalLength),
      );
      if (points.length > _sparsePointLimit ||
          isApexCarryRatioRealistic(plain.flight)) {
        return plain;
      }
      return _fitProblem(
        problemWith(focalLength, apexCarryWeight: apexCarryPriorWeight),
      );
    }

    final ({PerspectiveFlight flight, double cost}) assumed = solveFor(
      LaunchMotionFitter.assumedFocalLengthPerShortSide,
    );
    if (!isPinnedToBound(assumed.flight)) {
      return assumed.flight.rescaled(1 / scale);
    }
    ({PerspectiveFlight flight, double cost})? best;
    for (final double focalLength in _fallbackFocalLengthsPerShortSide) {
      final ({PerspectiveFlight flight, double cost}) retried = solveFor(
        focalLength,
      );
      if (isPinnedToBound(retried.flight) || !isRealistic(retried.flight)) {
        continue;
      }
      if (best == null || retried.cost < best.cost) best = retried;
    }
    return (best ?? assumed).flight.rescaled(1 / scale);
  }

  /// 다중 시작점 풀이 > 비용 최소 변수의 비행 (내부 픽셀)
  static ({PerspectiveFlight flight, double cost}) _fitProblem(
    _FitProblem problem,
  ) {
    ({List<double> variables, double cost})? best;
    for (final double speed in _startSpeeds) {
      for (final double elevation in _startElevations) {
        for (final double spin in _startSpins) {
          final ({List<double> variables, double cost}) solved = _solver.solve(
            problem.weightedResiduals,
            <double>[
              speed, elevation, 0, spin, _horizonPriorCenter, 0, 0, //
            ],
          );
          if (best == null || solved.cost < best.cost) best = solved;
        }
      }
    }
    return (
      flight: problem.toFlight(
        best!.variables,
        stepSeconds: PerspectiveFlight.defaultStepSeconds,
      ),
      cost: best.cost,
    );
  }

  /// 정점/캐리 비가 현실 범위 안인지 (착지 못 한 비행은 판정 안 함 = 안)
  static bool isApexCarryRatioRealistic(PerspectiveFlight flight) {
    if (!flight.hasLanded || flight.carryMeters <= 0) return true;
    final double ratio = flight.apexHeightMeters / flight.carryMeters;
    return ratio >= minimumApexCarryRatio && ratio <= maximumApexCarryRatio;
  }

  /// 착지까지 적분됐고 캐리·정점 높이가 현실 범위 안인지
  static bool isRealistic(PerspectiveFlight flight) =>
      flight.hasLanded &&
      flight.carryMeters >= minimumCarryMeters &&
      flight.carryMeters <= maximumCarryMeters &&
      flight.apexHeightMeters >= minimumApexMeters &&
      flight.apexHeightMeters <= maximumApexMeters;

  /// 맞춘 비행의 속도·발사각·옆 휨이 탐색 범위 끝에 붙었는지 (관측이 모자라 억지로 맞춘 신호)
  static bool isPinnedToBound(PerspectiveFlight flight) {
    final List<double> checkedVariables = <double>[
      flight.speedMetersPerSecond,
      flight.elevationRadians,
      flight.sideLiftRatio,
    ];
    for (int index = 0; index < checkedVariables.length; index++) {
      if (_solver.isAtBound(
        _pinCheckedVariableIndexes[index],
        checkedVariables[index],
      )) {
        return true;
      }
    }
    return false;
  }

  static TimedPixelPoint _scalePoint(TimedPixelPoint point, double scale) =>
      (timeSeconds: point.timeSeconds, x: point.x * scale, y: point.y * scale);
}

/// 맞춤 문제 (내부 픽셀): 변수 > 가중 잔차 (점별 x·y 오차 + 사전 조건 3개)
class _FitProblem {
  _FitProblem({
    required this.ballPoint,
    required this.points,
    required this.frameWidth,
    required this.frameHeight,
    required this.focalLengthPerShortSide,
    required this.cameraHeight,
    this.apexCarryWeight = 0,
  }) : _lastTimeSeconds = points.last.timeSeconds;

  final TimedPixelPoint ballPoint;
  final List<TimedPixelPoint> points;
  final double frameWidth;
  final double frameHeight;
  final double focalLengthPerShortSide;
  final double cameraHeight;
  // 0 보다 크면 정점/캐리 비가 현실 범위를 벗어난 만큼 오차 추가
  final double apexCarryWeight;
  final double _lastTimeSeconds;

  double get _softLossWidth =>
      PerspectiveFlightFitter.softLossWidthPerShortSide *
      math.min(frameWidth, frameHeight);

  PerspectiveFlight toFlight(
    List<double> variables, {
    required double stepSeconds,
    double? flightSecondsLimit,
  }) {
    final double horizonY = math.min(
      variables[4] * frameHeight,
      ballPoint.y - PerspectiveFlightFitter._horizonMarginPixels,
    );
    return PerspectiveFlight(
      ballPoint: ballPoint,
      launchTimeSeconds: ballPoint.timeSeconds + variables[6],
      speedMetersPerSecond: variables[0],
      elevationRadians: variables[1],
      headingRadians: variables[2],
      backspinRpm: variables[3],
      sideLiftRatio: variables[5],
      horizonY: horizonY,
      focalLengthPixels:
          focalLengthPerShortSide * math.min(frameWidth, frameHeight),
      cameraHeightMeters: cameraHeight,
      frameWidth: frameWidth,
      stepSeconds: stepSeconds,
      flightSecondsLimit:
          flightSecondsLimit ?? BallFlightSimulator.maximumFlightSeconds,
    );
  }

  /// 점별 오차에 soft L1 가중(1/√√(1+(e/c)²))을 곱한 x·y 잔차 + 사전 조건
  List<double> weightedResiduals(List<double> variables) {
    final PerspectiveFlight flight = toFlight(
      variables,
      stepSeconds: PerspectiveFlightFitter.fittingStepSeconds,
      // 마지막 관측 시각까지만 적분 (발사 시각 차 여유 포함)
      flightSecondsLimit: _lastTimeSeconds - ballPoint.timeSeconds + 0.2,
    );
    final double width = _softLossWidth;
    final List<double> residuals = <double>[];
    for (final TimedPixelPoint point in points) {
      final ({double x, double y})? fitted = flight.positionAt(
        point.timeSeconds,
      );
      // 모델이 이미 끝난 시각(착지 뒤): 큰 고정 오차
      final double deltaX = fitted == null ? width * 20 : fitted.x - point.x;
      final double deltaY = fitted == null ? width * 20 : fitted.y - point.y;
      final double error = math.sqrt(deltaX * deltaX + deltaY * deltaY);
      final double weight =
          1 / math.sqrt(math.sqrt(1 + (error / width) * (error / width)));
      residuals
        ..add(deltaX * weight)
        ..add(deltaY * weight);
    }
    residuals
      ..add(
        (variables[4] - PerspectiveFlightFitter._horizonPriorCenter) *
            PerspectiveFlightFitter._horizonPriorWeight,
      )
      ..add(variables[5] * PerspectiveFlightFitter._sideLiftPriorWeight)
      ..add(variables[6] * PerspectiveFlightFitter._launchShiftPriorWeight);
    if (apexCarryWeight > 0) residuals.add(_apexCarryRatioExcess(variables));
    return residuals;
  }

  /// 전체 비행의 정점/캐리 비가 현실 범위를 벗어난 양 x 가중 (범위 안이면 0)
  double _apexCarryRatioExcess(List<double> variables) {
    final PerspectiveFlight fullFlight = toFlight(
      variables,
      stepSeconds: PerspectiveFlightFitter.apexCarryStepSeconds,
    );
    if (!fullFlight.hasLanded || fullFlight.carryMeters <= 1) return 0;
    final double ratio = fullFlight.apexHeightMeters / fullFlight.carryMeters;
    final double excess = ratio > PerspectiveFlightFitter.maximumApexCarryRatio
        ? ratio - PerspectiveFlightFitter.maximumApexCarryRatio
        : math.max(PerspectiveFlightFitter.minimumApexCarryRatio - ratio, 0);
    return excess * apexCarryWeight;
  }
}
