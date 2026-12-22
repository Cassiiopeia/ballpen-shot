import 'dart:ui';

import 'package:ballpen_shot/features/auto_track/domain/flight_landing_completer.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_landing_extrapolator.dart';
import 'package:ballpen_shot/features/auto_track/domain/perspective_flight.dart';
import 'package:ballpen_shot/features/auto_track/domain/perspective_flight_fitter.dart';
import 'package:ballpen_shot/features/auto_track/domain/perspective_landing_refitter.dart';
import 'package:ballpen_shot/features/auto_track/domain/projective_parabola.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve_fitting.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 타구 맞춤 입력 (픽셀): 발사 지점(첫 관측 점), 정지 공 뒤 관측 점, 화면 크기
typedef PerspectiveFitInput = ({
  TimedPixelPoint ballPoint,
  List<TimedPixelPoint> observed,
  double frameWidth,
  double frameHeight,
});

/// 착지 편집 3D 꼬리 (#625): 관측 점 > 상승 맞춤(타구별 기억) > 사용자 착지로 다시 맞춤 > 실제 시간 간격 꼬리 점
/// 하강 모양·속도·시간은 3D 탄도가 정함 (원근으로 멀어지며 화면 속도가 줄어듦), 영상 끝으로 시간을 줄이지 않음
/// 대상 아님: 직접 찍은 타구(임팩트 시각 없음), 관측 경로 따라가기, 관측 점 부족, 맞춤 실패 (호출부가 2D 꼬리로)
abstract final class PerspectiveLandingTail {
  // 저장 좌표 > 픽셀 변환의 화면 짧은 변 (맞춤은 짧은 변 기준으로 다시 맞춤이라 값 자체는 상관없음)
  static const double referenceShortSidePixels = 1080;
  // 남은 착지 어긋남을 메우는 시간 (초, 꼬리 끝에서): 이음새 섞기와 같은 길이
  static const double landingBlendSeconds =
      FlightLandingExtrapolator.junctionBlendSeconds;

  // 상승 맞춤 기억: 끌기 한 번 동안 같은 타구 객체라 맞춤은 처음 한 번만 (null = 맞춤 실패)
  static final Expando<({PerspectiveFlight? flight})> _baseFitByFlight =
      Expando<({PerspectiveFlight? flight})>();

  /// 영상 가로/세로 > 픽셀 화면 크기 (짧은 변 referenceShortSidePixels)
  static ({double width, double height}) toFrameSize(double videoAspectRatio) =>
      videoAspectRatio >= 1
      ? (
          width: referenceShortSidePixels * videoAspectRatio,
          height: referenceShortSidePixels,
        )
      : (
          width: referenceShortSidePixels,
          height: referenceShortSidePixels / videoAspectRatio,
        );

  /// 타구 > 맞춤 입력 (첫 관측 점 = 발사 지점, 나머지 관측 점, 꼬리·가상 구간 안쪽 제외)
  static PerspectiveFitInput toFitInput(
    BallFlight flight,
    double videoAspectRatio,
  ) {
    final ({double width, double height}) frame = toFrameSize(videoAspectRatio);
    TimedPixelPoint toPixels(TrajectoryPoint point) => (
      timeSeconds: TrajectoryCurveFitting.toSeconds(point.time),
      x: point.position.dx * frame.width,
      y: point.position.dy * frame.height,
    );
    final List<TrajectoryPoint> observedPoints = flight.observedPoints;
    return (
      ballPoint: toPixels(observedPoints.first),
      observed: <TimedPixelPoint>[
        for (final TrajectoryPoint point in observedPoints.skip(1))
          toPixels(point),
      ],
      frameWidth: frame.width,
      frameHeight: frame.height,
    );
  }

  /// 관측 끝 뒤 storedLanding(저장 좌표)까지 꼬리 점 (끝 점 = storedLanding), 대상 아님·맞춤 실패면 null
  /// flight: 꼬리를 다시 그릴 타구 (외삽 꼬리가 있으면 그 앞까지가 관측)
  /// 같은 스레드에서 끝까지 계산 (상승 맞춤이 수 초라 화면에서는 LandingTailSolver 사용)
  static List<TrajectoryPoint>? toTailPoints(
    BallFlight flight,
    Offset storedLanding, {
    required double videoAspectRatio,
  }) {
    final PerspectiveFitInput? input = toEligibleInput(
      flight,
      videoAspectRatio,
    );
    if (input == null) return null;
    final PerspectiveFlight? base = _baseFitOf(flight, input);
    return base == null ? null : solveWithBase(base, input, storedLanding);
  }

  /// 3D 다시 맞춤 대상이면 맞춤 입력 (직접 찍은 타구·관측 경로 따라가기·관측 점 부족은 null)
  static PerspectiveFitInput? toEligibleInput(
    BallFlight flight,
    double videoAspectRatio,
  ) =>
      flight.impactTime == null ||
          flight.isPathFollowing ||
          videoAspectRatio <= 0 ||
          flight.observedPoints.length <=
              FlightLandingCompleter.minimumObservedPointCount
      ? null
      : toFitInput(flight, videoAspectRatio);

  /// 상승 관측 맞춤 (무거움: 수백 ms ~ 수 초)
  static PerspectiveFlight? fitBase(PerspectiveFitInput input) =>
      PerspectiveFlightFitter.fit(
        ballPoint: input.ballPoint,
        points: input.observed,
        frameWidth: input.frameWidth,
        frameHeight: input.frameHeight,
        minimumPoints: FlightLandingCompleter.minimumObservedPointCount,
      );

  /// 상승 맞춤 > 사용자 착지로 다시 맞춤 > 꼬리 점, 받을 수 없으면 null
  static List<TrajectoryPoint>? solveWithBase(
    PerspectiveFlight base,
    PerspectiveFitInput input,
    Offset storedLanding,
  ) {
    final ({double x, double y}) landing = (
      x: storedLanding.dx * input.frameWidth,
      y: storedLanding.dy * input.frameHeight,
    );
    final PerspectiveFlight? refitted = PerspectiveLandingRefitter.refit(
      base: base,
      observed: input.observed,
      landing: landing,
      frameWidth: input.frameWidth,
      frameHeight: input.frameHeight,
    );
    if (refitted == null) return null;
    final List<TimedPixelPoint>? pixels = _sampleToLanding(
      refitted,
      input,
      landing,
    );
    if (pixels == null) return null;
    return <TrajectoryPoint>[
      for (final TimedPixelPoint point in pixels)
        TrajectoryPoint(
          time: Duration(
            microseconds: (point.timeSeconds * Duration.microsecondsPerSecond)
                .round(),
          ),
          position: Offset(
            point.x / input.frameWidth,
            point.y / input.frameHeight,
          ),
        ),
    ];
  }

  /// 상승 관측 맞춤 (타구 객체마다 한 번)
  static PerspectiveFlight? _baseFitOf(
    BallFlight flight,
    PerspectiveFitInput input,
  ) {
    final ({PerspectiveFlight? flight})? remembered = _baseFitByFlight[flight];
    if (remembered != null) return remembered.flight;
    final PerspectiveFlight? fitted = fitBase(input);
    _baseFitByFlight[flight] = (flight: fitted);
    return fitted;
  }

  /// 관측 끝 뒤 1/15초 간격 표본 > 착지 시각 (시작 차이·착지 차이는 smoothstep으로 메움), 착지 전에 그릴 범위 밖이면 null
  static List<TimedPixelPoint>? _sampleToLanding(
    PerspectiveFlight flight,
    PerspectiveFitInput input,
    ({double x, double y}) landing,
  ) {
    final TimedPixelPoint last = input.observed.last;
    final double endTimeSeconds = flight.landingTimeSeconds;
    final ({double x, double y})? modelAtLast = flight.positionAt(
      last.timeSeconds,
    );
    final ({double x, double y})? modelLanding =
        PerspectiveLandingRefitter.landingPositionOf(flight);
    if (modelAtLast == null ||
        modelLanding == null ||
        endTimeSeconds <=
            last.timeSeconds +
                FlightLandingExtrapolator.tailPointSpacingSeconds) {
      return null;
    }
    final List<TimedPixelPoint> sampled = FlightLandingExtrapolator.sampleTail(
      flight,
      last: last,
      junctionOffset: (x: last.x - modelAtLast.x, y: last.y - modelAtLast.y),
      endTimeSeconds: endTimeSeconds,
      frameWidth: input.frameWidth,
      frameHeight: input.frameHeight,
    );
    if (sampled.isEmpty || sampled.last.timeSeconds < endTimeSeconds - 1e-3) {
      return null;
    }
    final ({double x, double y}) landingOffset = (
      x: landing.x - modelLanding.x,
      y: landing.y - modelLanding.y,
    );
    return <TimedPixelPoint>[
      for (final TimedPixelPoint point in sampled)
        _withLandingOffset(point, landingOffset, endTimeSeconds),
    ];
  }

  /// 꼬리 끝 landingBlendSeconds 안쪽 점에 착지 차이를 smoothstep 비율로 더함 (끝 점 = 사용자 착지)
  static TimedPixelPoint _withLandingOffset(
    TimedPixelPoint point,
    ({double x, double y}) landingOffset,
    double endTimeSeconds,
  ) {
    final double progress =
        (1 - (endTimeSeconds - point.timeSeconds) / landingBlendSeconds).clamp(
          0.0,
          1.0,
        );
    final double share = progress * progress * (3 - 2 * progress);
    return (
      timeSeconds: point.timeSeconds,
      x: point.x + landingOffset.x * share,
      y: point.y + landingOffset.y * share,
    );
  }
}
