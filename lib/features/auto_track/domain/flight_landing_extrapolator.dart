import 'dart:math' as math;

import 'perspective_flight.dart';
import 'perspective_flight_fitter.dart';
import 'projective_parabola.dart';

/// 착지 외삽 결과: 마지막 관측 뒤 꼬리 점(픽셀, 시간순), 착지까지 닿았는지, 완전 신뢰인지, 맞춤 오차(내부 픽셀)
/// 완전 신뢰 아님 = 관측 시간 비례로 짧게 자른 추정 (옅게 그림)
typedef FlightLandingTail = ({
  List<TimedPixelPoint> points,
  bool isLandingReached,
  bool isFullTrust,
  double fitErrorPixels,
});

/// 착지 외삽 (#249): 원근 비행 맞춤 > 신뢰도에 따라 마지막 관측 뒤 정점·하강·착지 꼬리 점
/// 신뢰 3단계: 오차 작음(착지까지, 하강을 일부만 봤으면 기준 강화) / 보통(관측 시간 비례로 짧게, 착지 표시 없음) / 큼·비현실 값(붙이지 않음)
/// 땅 근처까지 내려온 관측(오르막 착지 등 평지 가정이 틀리는 경우): 짧게만 잇고 거기를 착지로 표시
/// 꼬리 시작은 마지막 관측 점과 이어지게 차이를 서서히 줄임 (관측 위치 우선)
abstract final class FlightLandingExtrapolator {
  // 맞춤 오차 기준 (내부 픽셀, 짧은 변 1080 기준): 이하 착지까지, 이하 짧게, 넘으면 외삽 안 함
  static const double fullTrustErrorPixels = 3;
  static const double partialTrustErrorPixels = 8;
  // 하강을 일부만 보고 땅 근처는 못 본 타구의 착지까지 기준 (본 하강과 조금만 어긋나도 남은 하강 차이가 커짐)
  static const double observedDescentFullTrustErrorPixels = 2;
  // 하강 관측 인정: 화면 최고점 뒤 관측 시간(초)·내려온 높이(짧은 변 비율)
  static const double minimumObservedDescentSeconds = 0.3;
  static const double minimumObservedDescentPerShortSide = 0.02;
  // 보통 신뢰일 때 외삽 시간 상한 = 관측 시간 x 배수 (범위 끝에 붙은 맞춤은 더 짧게)
  static const double partialExtensionPerObservedSpan = 1;
  static const double pinnedExtensionPerObservedSpan = 0.5;
  // 보통 신뢰일 때 외삽 시간 절대 상한 (초)
  static const double maximumPartialExtensionSeconds = 1;
  // 땅 근처 하강 인정: 화면 최고점에서 내려온 높이 / 정지 공에서 최고점까지 오른 높이
  static const double landedDescentPerRise = 0.25;
  // 땅 근처 하강일 때 꼬리 길이 상한 (초)
  static const double landedDescentTailSeconds = 0.1;
  // 꼬리 점 간격 (초): 곡선이 점을 지나며 머리 속도가 물리 속도를 따름
  static const double tailPointSpacingSeconds = 1 / 15;
  // 마지막 관측 점과 모델 위치 차이를 0으로 줄이는 시간 (초)
  static const double junctionBlendSeconds = 0.5;
  // 그릴 수 있는 범위 (화면 크기 배수): 화면 밖은 잘려 그려지고, 이 밖이면 거기서 끝
  static const double minimumDrawableRatio = -1;
  static const double maximumDrawableRatio = 2;
  // 맞춤 오차에서 빼는 가장 큰 오차 비율 (튄 점 영향 제거)
  static const double trimmedWorstFraction = 0.1;

  /// observed: 맞춤에 쓴 관측 점 (시간순, 픽셀), videoEndSeconds: 영상 끝 시각 (0 이하 = 모름)
  /// 신뢰도가 모자라거나 영상 끝까지 남은 시간이 없으면 null
  static FlightLandingTail? extend({
    required PerspectiveFlight flight,
    required List<TimedPixelPoint> observed,
    required double frameWidth,
    required double frameHeight,
    double videoEndSeconds = 0,
  }) {
    if (observed.isEmpty) return null;
    final double canonicalScale =
        PerspectiveFlightFitter.canonicalShortSidePixels /
        math.min(frameWidth, frameHeight);
    final double fitErrorPixels =
        trimmedRootMeanSquareError(flight, observed) * canonicalScale;
    final TimedPixelPoint last = observed.last;
    final double shortSidePixels = math.min(frameWidth, frameHeight);
    final bool hasObservedDescent = _hasObservedDescent(
      observed,
      shortSidePixels,
    );
    final ({double endTimeSeconds, bool isFullTrust})? reach = _resolveReach(
      flight,
      fitErrorPixels: fitErrorPixels,
      fullTrustErrorPixels: hasObservedDescent
          ? observedDescentFullTrustErrorPixels
          : fullTrustErrorPixels,
      isDescentNearGround:
          hasObservedDescent &&
          _isDescentNearGround(observed, flight.ballPoint),
      lastTimeSeconds: last.timeSeconds,
      observedSpanSeconds: last.timeSeconds - flight.ballPoint.timeSeconds,
    );
    if (reach == null) return null;
    // 영상 끝 뒤는 그리지 않음 (재생이 닿지 않는 착지는 표시하지 않음)
    final bool isCutAtVideoEnd =
        videoEndSeconds > 0 && videoEndSeconds < reach.endTimeSeconds;
    final double endTimeSeconds = isCutAtVideoEnd
        ? videoEndSeconds
        : reach.endTimeSeconds;
    if (endTimeSeconds <= last.timeSeconds + tailPointSpacingSeconds / 2) {
      return null;
    }
    final ({double x, double y})? modelAtLast = flight.positionAt(
      last.timeSeconds,
    );
    if (modelAtLast == null) return null;
    final List<TimedPixelPoint> points = sampleTail(
      flight,
      last: last,
      junctionOffset: (x: last.x - modelAtLast.x, y: last.y - modelAtLast.y),
      endTimeSeconds: endTimeSeconds,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
    );
    if (points.isEmpty) return null;
    // 착지 표시는 완전 신뢰 + 영상 안 + 그릴 수 있는 범위 안에서 착지 시각까지 닿은 꼬리만
    final bool isLandingReached =
        reach.isFullTrust &&
        !isCutAtVideoEnd &&
        points.last.timeSeconds >= endTimeSeconds - 1e-6;
    return (
      points: points,
      isLandingReached: isLandingReached,
      isFullTrust: reach.isFullTrust,
      fitErrorPixels: fitErrorPixels,
    );
  }

  /// 신뢰도 > 꼬리 끝 시각, 완전 신뢰 여부 (외삽하지 않으면 null)
  static ({double endTimeSeconds, bool isFullTrust})? _resolveReach(
    PerspectiveFlight flight, {
    required double fitErrorPixels,
    required double fullTrustErrorPixels,
    required bool isDescentNearGround,
    required double lastTimeSeconds,
    required double observedSpanSeconds,
  }) {
    final double landingTimeSeconds = flight.landingTimeSeconds;
    if (!PerspectiveFlightFitter.isRealistic(flight) ||
        fitErrorPixels > partialTrustErrorPixels ||
        landingTimeSeconds <= lastTimeSeconds + tailPointSpacingSeconds / 2) {
      return null;
    }
    // 땅 근처까지 본 하강: 모델 착지 시각보다 관측 끝을 믿음 (지면 높이가 정지 공과 다를 수 있음)
    if (isDescentNearGround) {
      return (
        endTimeSeconds: math.min(
          landingTimeSeconds,
          lastTimeSeconds + landedDescentTailSeconds,
        ),
        isFullTrust: true,
      );
    }
    final bool isPinned = PerspectiveFlightFitter.isPinnedToBound(flight);
    if (fitErrorPixels <= fullTrustErrorPixels && !isPinned) {
      return (endTimeSeconds: landingTimeSeconds, isFullTrust: true);
    }
    final double ratio = isPinned
        ? pinnedExtensionPerObservedSpan
        : partialExtensionPerObservedSpan;
    final double extensionSeconds = math.min(
      observedSpanSeconds * ratio,
      maximumPartialExtensionSeconds,
    );
    return (
      endTimeSeconds: math.min(
        landingTimeSeconds,
        lastTimeSeconds + extensionSeconds,
      ),
      isFullTrust: false,
    );
  }

  /// 마지막 관측 뒤 일정 간격 + 끝 시각 점, 시작 차이는 smoothstep으로 0까지 (그릴 수 있는 범위 밖이면 거기서 끝)
  /// 착지 자동 완성(FlightLandingCompleter)도 같은 표본을 씀
  static List<TimedPixelPoint> sampleTail(
    PerspectiveFlight flight, {
    required TimedPixelPoint last,
    required ({double x, double y}) junctionOffset,
    required double endTimeSeconds,
    required double frameWidth,
    required double frameHeight,
  }) {
    final List<double> times = <double>[
      for (
        double time = last.timeSeconds + tailPointSpacingSeconds;
        time < endTimeSeconds - tailPointSpacingSeconds / 2;
        time += tailPointSpacingSeconds
      )
        time,
      // 착지 시각 표본은 적분 마지막 칸 안쪽으로
      endTimeSeconds - 1e-6,
    ];
    final List<TimedPixelPoint> points = <TimedPixelPoint>[];
    for (final double time in times) {
      final ({double x, double y})? model = flight.positionAt(time);
      if (model == null) break;
      final double progress = ((time - last.timeSeconds) / junctionBlendSeconds)
          .clamp(0.0, 1.0);
      final double remaining = 1 - progress * progress * (3 - 2 * progress);
      final TimedPixelPoint point = (
        timeSeconds: time,
        x: model.x + junctionOffset.x * remaining,
        y: model.y + junctionOffset.y * remaining,
      );
      if (!_isDrawable(point, frameWidth, frameHeight)) break;
      points.add(point);
    }
    return points;
  }

  /// 화면 최고점 뒤로 충분히 내려온 관측이 있는지 (정점 뒤 하강을 이미 봄)
  static bool _hasObservedDescent(
    List<TimedPixelPoint> observed,
    double shortSidePixels,
  ) {
    TimedPixelPoint apex = observed.first;
    for (final TimedPixelPoint point in observed) {
      if (point.y < apex.y) apex = point;
    }
    final TimedPixelPoint last = observed.last;
    return last.timeSeconds - apex.timeSeconds >=
            minimumObservedDescentSeconds &&
        last.y - apex.y >= shortSidePixels * minimumObservedDescentPerShortSide;
  }

  /// 화면 최고점에서 오른 높이의 일정 비율 넘게 다시 내려왔는지 (땅 근처에서 놓친 하강)
  static bool _isDescentNearGround(
    List<TimedPixelPoint> observed,
    TimedPixelPoint ballPoint,
  ) {
    final double apexY = observed
        .map((TimedPixelPoint point) => point.y)
        .reduce(math.min);
    final double rise = ballPoint.y - apexY;
    return rise > 0 && (observed.last.y - apexY) / rise >= landedDescentPerRise;
  }

  static bool _isDrawable(
    TimedPixelPoint point,
    double frameWidth,
    double frameHeight,
  ) =>
      point.x.isFinite &&
      point.y.isFinite &&
      point.x >= frameWidth * minimumDrawableRatio &&
      point.x <= frameWidth * maximumDrawableRatio &&
      point.y >= frameHeight * minimumDrawableRatio &&
      point.y <= frameHeight * maximumDrawableRatio;

  /// 관측 점 오차 (픽셀) > 가장 큰 10%를 뺀 제곱평균제곱근
  static double trimmedRootMeanSquareError(
    PerspectiveFlight flight,
    List<TimedPixelPoint> observed,
  ) {
    final List<double> errors = <double>[
      for (final TimedPixelPoint point in observed) _errorAt(flight, point),
    ]..sort();
    final int keptCount = math.max(
      1,
      (errors.length * (1 - trimmedWorstFraction)).ceil(),
    );
    double sum = 0;
    for (int index = 0; index < keptCount; index++) {
      sum += errors[index] * errors[index];
    }
    return math.sqrt(sum / keptCount);
  }

  static double _errorAt(PerspectiveFlight flight, TimedPixelPoint point) {
    final ({double x, double y})? fitted = flight.positionAt(point.timeSeconds);
    if (fitted == null) return double.maxFinite / 1e6;
    final double deltaX = fitted.x - point.x;
    final double deltaY = fitted.y - point.y;
    return math.sqrt(deltaX * deltaX + deltaY * deltaY);
  }
}
