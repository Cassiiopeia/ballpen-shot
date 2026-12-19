import 'dart:math' as math;

import 'bounded_least_squares_solver.dart';
import 'flight_landing_extrapolator.dart';
import 'perspective_flight.dart';
import 'perspective_flight_fitter.dart';
import 'projective_parabola.dart';

/// 착지 지정 비행 다시 맞춤 (#625): 상승 관측 맞춤 + 사용자 착지 > 그 착지에 떨어지는 3D 탄도
/// 변수 6개: 발사 속도, 발사각, 좌우 방향, 백스핀, 지평선 높이, 옆 휨 비. 발사 시각·초점거리·카메라 높이는 상승 맞춤 그대로
/// 지평선을 푸는 이유: 뒤에서 본 착지 화면 높이는 지평선 근처라 거의 깊이(캐리)만 알려 줌, 지평선을 고정하면 착지가 움직이지 않음
/// 받지 않음 2가지: 상승 관측과 크게 어긋남, 비현실 캐리·정점
abstract final class PerspectiveLandingRefitter {
  // 착지 잔차 가중: 관측 점 하나보다 크게, 관측 전체(수십 점)를 누를 만큼은 아니게
  static const double landingWeight = 10;
  // 받는 상승 관측 오차 상한 (내부 픽셀, 짧은 변 1080 기준, 가장 큰 10% 뺌): 착지 외삽 보통 신뢰와 같은 값
  static const double maximumObservedErrorPixels =
      FlightLandingExtrapolator.partialTrustErrorPixels;
  // 받는 착지 어긋남 상한 (짧은 변 비율): 남은 차이는 꼬리 끝에서 서서히 메움
  static const double maximumLandingErrorPerShortSide = 0.03;
  static const int maximumIterationCount = 30;
  // 발사 속도 탐색 범위 (상승 맞춤 속도 배수): 상승 관측이 허락하는 범위 안에서만
  static const double minimumSpeedRatio = 0.5;
  static const double maximumSpeedRatio = 1.8;
  // 사전 조건: 옆 휨 0 (맞춤과 같은 세기), 지평선은 상승 맞춤 근처 (짧은 변 비율 1%당 내부 픽셀 0.5)
  static const double _sideLiftPriorWeight = 10;
  static const double _horizonPriorWeightPerShortSide = 50;
  // 지평선은 정지 공보다 이만큼 위, 화면 위쪽 끝은 높이 5% (내부 픽셀, 비율)
  static const double _horizonMarginPixels = 5;
  static const double _highestHorizonPerHeight = 0.05;

  /// base: 상승 관측 맞춤, observed: 맞춤에 쓴 관측 점 (픽셀, 시간순), landing: 사용자 착지 (픽셀)
  /// 받을 수 없으면 null (위 2가지)
  static PerspectiveFlight? refit({
    required PerspectiveFlight base,
    required List<TimedPixelPoint> observed,
    required ({double x, double y}) landing,
    required double frameWidth,
    required double frameHeight,
  }) {
    if (observed.isEmpty) return null;
    final double shortSide = math.min(frameWidth, frameHeight);
    final _LandingProblem problem = _LandingProblem(
      base: base,
      observed: observed,
      landing: landing,
      frameHeight: frameHeight,
      shortSide: shortSide,
    );
    final ({List<double> variables, double cost}) solved = problem.solver
        .solve(problem.weightedResiduals, <double>[
          base.speedMetersPerSecond,
          base.elevationRadians,
          base.headingRadians,
          base.backspinRpm,
          base.horizonY,
          base.sideLiftRatio,
        ]);
    final PerspectiveFlight flight = problem.toFlight(
      solved.variables,
      stepSeconds: PerspectiveFlight.defaultStepSeconds,
    );
    return _isAcceptable(flight, problem) ? flight : null;
  }

  /// 현실 범위 + 상승 관측 오차 + 착지 어긋남 확인
  static bool _isAcceptable(PerspectiveFlight flight, _LandingProblem problem) {
    if (!PerspectiveFlightFitter.isRealistic(flight)) return false;
    final double canonicalScale =
        PerspectiveFlightFitter.canonicalShortSidePixels / problem.shortSide;
    final double observedError =
        FlightLandingExtrapolator.trimmedRootMeanSquareError(
          flight,
          problem.observed,
        ) *
        canonicalScale;
    final ({double x, double y})? modelLanding = landingPositionOf(flight);
    if (observedError > maximumObservedErrorPixels || modelLanding == null) {
      return false;
    }
    final double landingError = math.sqrt(
      math.pow(modelLanding.x - problem.landing.x, 2) +
          math.pow(modelLanding.y - problem.landing.y, 2),
    );
    return landingError <= maximumLandingErrorPerShortSide * problem.shortSide;
  }

  /// 지면 착지 화면 위치 (적분 마지막 칸 안쪽)
  static ({double x, double y})? landingPositionOf(PerspectiveFlight flight) =>
      flight.positionAt(flight.landingTimeSeconds - 1e-6);
}

/// 다시 맞춤 문제 (분석 픽셀): 변수 > 관측 x·y 잔차(soft L1) + 착지 x·y 잔차 + 사전 조건 2개
class _LandingProblem {
  _LandingProblem({
    required this.base,
    required this.observed,
    required this.landing,
    required this.frameHeight,
    required this.shortSide,
  }) : solver = BoundedLeastSquaresSolver(
         lowerBounds: <double>[
           math.max(
             10,
             base.speedMetersPerSecond *
                 PerspectiveLandingRefitter.minimumSpeedRatio,
           ),
           0.05, -1.2, 1000, //
           frameHeight * PerspectiveLandingRefitter._highestHorizonPerHeight,
           -0.8,
         ],
         upperBounds: <double>[
           math.min(
             90,
             base.speedMetersPerSecond *
                 PerspectiveLandingRefitter.maximumSpeedRatio,
           ),
           1.0, 1.2, 10000, //
           base.ballPoint.y - PerspectiveLandingRefitter._horizonMarginPixels,
           0.8,
         ],
         variableScales: <double>[5, 0.05, 0.05, 800, shortSide * 0.02, 0.05],
         maximumIterationCount:
             PerspectiveLandingRefitter.maximumIterationCount,
       );

  final PerspectiveFlight base;
  final List<TimedPixelPoint> observed;
  final ({double x, double y}) landing;
  final double frameHeight;
  final double shortSide;
  final BoundedLeastSquaresSolver solver;

  PerspectiveFlight toFlight(
    List<double> variables, {
    required double stepSeconds,
  }) => PerspectiveFlight(
    ballPoint: base.ballPoint,
    launchTimeSeconds: base.launchTimeSeconds,
    speedMetersPerSecond: variables[0],
    elevationRadians: variables[1],
    headingRadians: variables[2],
    backspinRpm: variables[3],
    sideLiftRatio: variables[5],
    horizonY: variables[4],
    focalLengthPixels: base.focalLengthPixels,
    cameraHeightMeters: base.cameraHeightMeters,
    frameWidth: base.frameWidth,
    stepSeconds: stepSeconds,
  );

  /// 관측 오차에 soft L1 가중(맞춤과 같은 폭)을 곱한 잔차 + 착지 잔차 + 사전 조건
  List<double> weightedResiduals(List<double> variables) {
    final PerspectiveFlight flight = toFlight(
      variables,
      stepSeconds: PerspectiveFlightFitter.fittingStepSeconds,
    );
    final double width =
        PerspectiveFlightFitter.softLossWidthPerShortSide * shortSide;
    final List<double> residuals = <double>[];
    for (final TimedPixelPoint point in observed) {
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
    final ({double x, double y})? modelLanding =
        PerspectiveLandingRefitter.landingPositionOf(flight);
    const double weight = PerspectiveLandingRefitter.landingWeight;
    residuals
      ..add(
        modelLanding == null
            ? width * 20
            : (modelLanding.x - landing.x) * weight,
      )
      ..add(
        modelLanding == null
            ? width * 20
            : (modelLanding.y - landing.y) * weight,
      )
      ..add(variables[5] * PerspectiveLandingRefitter._sideLiftPriorWeight)
      ..add(
        (variables[4] - base.horizonY) /
            shortSide *
            PerspectiveLandingRefitter._horizonPriorWeightPerShortSide,
      );
    return residuals;
  }
}
