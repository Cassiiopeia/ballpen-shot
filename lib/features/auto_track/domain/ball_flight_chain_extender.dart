import 'dart:math' as math;
import 'dart:typed_data';

import 'ball_flight_tracker.dart';
import 'ball_flight_tracker_settings.dart';
import 'heatmap_plane.dart';

/// 예측 가설 1개: 위치(px), 순방향 시간 속도(px/프레임), 감쇠 등속 가설 여부
typedef _FlightPrediction = ({
  double x,
  double y,
  double velocityX,
  double velocityY,
  bool isDamped,
});

/// 연쇄 한 프레임 연장: 예측 가설 > 예측 창 봉우리 > 허용 반경·최소 이동·정지 물체·방향 원뿔 > 점수 최소 봉우리
class BallFlightChainExtender {
  BallFlightChainExtender({
    required this.source,
    required this.settings,
    required this.firstFrame,
    required this.lastFrame,
  }) : extendThreshold = roundToFloat32(
         settings.seedThreshold * settings.extendShare,
       );

  final FlightPeakSource source;
  final BallFlightTrackerSettings settings;
  // 연장 가능 프레임 범위 (이탈 다음 프레임 ~ 마지막 프레임)
  final int firstFrame;
  final int lastFrame;
  // 연장 문턱 (float32 비교, 원본 tau x extend_share)
  final double extendThreshold;

  bool _isFrameInRange(int frame) => frame >= firstFrame && frame <= lastFrame;

  /// 뒤로 연장 (원본 extend direction -1): 놓침 허용을 넘거나 범위를 벗어나면 끝
  Future<List<FlightChainPoint>> extendBackward(
    List<FlightChainPoint> chain,
  ) async {
    List<FlightChainPoint> extended = chain;
    int missCount = 0;
    int frame = chain.first.frame;
    while (missCount <= settings.maximumMissFrames) {
      frame -= 1;
      if (!_isFrameInRange(frame)) break;
      final FlightChainPoint? best = await findBestCandidate(
        extended,
        frame,
        -1,
      );
      if (best == null) {
        missCount++;
        continue;
      }
      missCount = 0;
      extended = <FlightChainPoint>[best, ...extended];
    }
    return extended;
  }

  /// frame 에서 조건을 통과한 봉우리 중 점수 최소 (quadratic: 예측 거리, 그 외: 거리 / 허용 반경, 동률은 먼저 본 것)
  /// direction: 1 앞으로, -1 뒤로
  Future<FlightChainPoint?> findBestCandidate(
    List<FlightChainPoint> chain,
    int frame,
    int direction,
  ) async {
    final FlightChainPoint anchor = direction > 0 ? chain.last : chain.first;
    final int gap = (frame - anchor.frame).abs();
    const double halfWindow = BallFlightTracker.trackWindowPixels / 2;
    FlightChainPoint? best;
    double bestScore = 0;
    for (final _FlightPrediction prediction in _predict(
      chain,
      frame,
      direction,
    )) {
      final double expectedStep =
          lengthOf(prediction.velocityX, prediction.velocityY) * gap;
      final double radius = math.max(
        settings.gateMinimumRadiusPixels,
        settings.gateSpeedShare *
            (settings.isGateByTravel && prediction.isDamped
                ? lengthOf(prediction.x - anchor.x, prediction.y - anchor.y)
                : expectedStep),
      );
      final List<HeatmapPeak> peaks = await findThresholdedPeaks(
        source,
        frame,
        left: prediction.x - halfWindow,
        top: prediction.y - halfWindow,
        right: prediction.x + halfWindow,
        bottom: prediction.y + halfWindow,
        threshold: extendThreshold,
      );
      for (final HeatmapPeak peak in peaks) {
        final double distance = lengthOf(
          peak.x - prediction.x,
          peak.y - prediction.y,
        );
        if (distance > radius) continue;
        final double stepX = (peak.x - anchor.x) * direction;
        final double stepY = (peak.y - anchor.y) * direction;
        if (lengthOf(stepX, stepY) < settings.minimumStepPerFrame * gap) {
          continue;
        }
        if (_isStalled(chain, peak, frame, direction)) continue;
        final bool isOutsideCone =
            expectedStep >= settings.coneMinimumStepPixels &&
            angleDegreesBetween(
                  stepX,
                  stepY,
                  prediction.velocityX,
                  prediction.velocityY,
                ) >
                settings.coneDegrees;
        if (isOutsideCone) continue;
        final double score = settings.predictor == FlightPredictorKind.quadratic
            ? distance
            : distance / radius;
        if (best == null || score < bestScore) {
          best = toChainPoint(frame, peak);
          bestScore = score;
        }
      }
    }
    return best;
  }

  /// 정지 물체 판정: 기준 점(lookback 점 전 또는 lookback 프레임 이상 전 점)에서 stallPixels 안
  bool _isStalled(
    List<FlightChainPoint> chain,
    HeatmapPeak peak,
    int frame,
    int direction,
  ) {
    final int lookback = settings.stallLookback;
    FlightChainPoint? reference;
    if (settings.isStallByFrames) {
      // 연장 방향 끝부터 lookback 프레임 이상 떨어진 첫 점
      final Iterable<FlightChainPoint> fromEnd = direction > 0
          ? chain.reversed
          : chain;
      for (final FlightChainPoint point in fromEnd) {
        if ((frame - point.frame).abs() >= lookback) {
          reference = point;
          break;
        }
      }
    } else {
      if (chain.length < lookback) return false;
      reference = direction > 0
          ? chain[chain.length - lookback]
          : chain[lookback - 1];
    }
    return reference != null &&
        lengthOf(peak.x - reference.x, peak.y - reference.y) <
            settings.stallPixels;
  }

  /// 예측 가설 목록: 2차 맞춤 (+ quadraticAndDamped 면 감쇠 등속)
  List<_FlightPrediction> _predict(
    List<FlightChainPoint> chain,
    int frame,
    int direction,
  ) {
    final bool isForward = frame > chain.last.frame;
    final List<FlightChainPoint> recent = isForward
        ? chain.sublist(math.max(0, chain.length - settings.fitPointCount))
        : chain.sublist(0, math.min(chain.length, settings.fitPointCount));
    return <_FlightPrediction>[
      _fitPolynomialAt(recent, frame),
      if (settings.predictor == FlightPredictorKind.quadraticAndDamped &&
          chain.length >= 2)
        _predictDampedVelocity(chain, frame, direction),
    ];
  }

  /// 감쇠 등속 예측: 연장 방향 마지막 두 점 속도 x 이동 비율^k 누적 (점 3개 미만이면 비율 1)
  _FlightPrediction _predictDampedVelocity(
    List<FlightChainPoint> chain,
    int frame,
    int direction,
  ) {
    final List<FlightChainPoint> ordered = direction > 0
        ? chain
        : chain.reversed.toList();
    final FlightChainPoint last = ordered[ordered.length - 1];
    final FlightChainPoint previous = ordered[ordered.length - 2];
    final int lastGap = (last.frame - previous.frame).abs();
    // 연장 방향 시간 기준 속도
    final double velocityX = (last.x - previous.x) / lastGap;
    final double velocityY = (last.y - previous.y) / lastGap;
    double ratio = 1.0;
    if (ordered.length >= 3) {
      final FlightChainPoint before = ordered[ordered.length - 3];
      final int beforeGap = (previous.frame - before.frame).abs();
      final double speedBefore =
          lengthOf(previous.x - before.x, previous.y - before.y) / beforeGap;
      if (speedBefore > 1e-6) {
        ratio = math
            .pow(
              lengthOf(velocityX, velocityY) / speedBefore,
              2.0 / (lastGap + beforeGap),
            )
            .toDouble()
            .clamp(settings.dampMinimumRatio, settings.dampMaximumRatio);
      }
    }
    final int stepCount = (frame - last.frame).abs();
    double travelFactor = 0;
    for (int step = 1; step <= stepCount; step++) {
      travelFactor += math.pow(ratio, step.toDouble());
    }
    final double decay = math.pow(ratio, stepCount.toDouble()).toDouble();
    return (
      x: last.x + velocityX * travelFactor,
      y: last.y + velocityY * travelFactor,
      velocityX: velocityX * decay * direction,
      velocityY: velocityY * decay * direction,
      isDamped: true,
    );
  }

  /// 상자 안 문턱 이상 봉우리 (공급 순서 유지, null 은 빈 목록)
  static Future<List<HeatmapPeak>> findThresholdedPeaks(
    FlightPeakSource source,
    int frame, {
    required double left,
    required double top,
    required double right,
    required double bottom,
    required double threshold,
  }) async {
    final List<HeatmapPeak>? peaks = await source.findPeaksInBox(
      frame,
      left,
      top,
      right,
      bottom,
    );
    if (peaks == null) return const <HeatmapPeak>[];
    return <HeatmapPeak>[
      for (final HeatmapPeak peak in peaks)
        if (peak.probability >= threshold &&
            peak.x >= left &&
            peak.x <= right &&
            peak.y >= top &&
            peak.y <= bottom)
          peak,
    ];
  }

  /// 실수 > 가장 가까운 float32 값 (원본 float32 배열과 Python float 비교 재현)
  static double roundToFloat32(double precise) =>
      (Float32List(1)..[0] = precise)[0];

  /// 2차원 벡터 길이
  static double lengthOf(double x, double y) => math.sqrt(x * x + y * y);

  /// 두 벡터 방향 차 (도, 길이 곱 1e-6 미만이면 0)
  static double angleDegreesBetween(
    double ax,
    double ay,
    double bx,
    double by,
  ) {
    final double norm = lengthOf(ax, ay) * lengthOf(bx, by);
    if (norm < 1e-6) return 0;
    final double cosine = ((ax * bx + ay * by) / norm).clamp(-1.0, 1.0);
    return math.acos(cosine) * (180 / math.pi);
  }

  /// 봉우리 > 연쇄 점
  static FlightChainPoint toChainPoint(int frame, HeatmapPeak peak) =>
      (frame: frame, x: peak.x, y: peak.y, probability: peak.probability);
}

/// 최소제곱 다항 맞춤 (시간 원점 = frame, 4점 이상 2차, 아니면 직선) > 위치·속도
/// 원본 flight2_track.fit_at 과 같은 연산 순서 (정규방정식 크라메르 풀이, np.polyfit 과 같은 해)
_FlightPrediction _fitPolynomialAt(List<FlightChainPoint> points, int frame) {
  final List<double> powerSums = List<double>.filled(5, 0);
  final List<double> xMoments = List<double>.filled(3, 0);
  final List<double> yMoments = List<double>.filled(3, 0);
  for (final FlightChainPoint point in points) {
    final double time = (point.frame - frame).toDouble();
    double power = 1.0;
    for (int order = 0; order < 5; order++) {
      powerSums[order] += power;
      if (order < 3) {
        xMoments[order] += point.x * power;
        yMoments[order] += point.y * power;
      }
      power *= time;
    }
  }
  final bool isQuadratic = points.length >= 4;
  final (double, double) xFit = isQuadratic
      ? _solveQuadraticFit(powerSums, xMoments)
      : _solveLinearFit(powerSums, xMoments);
  final (double, double) yFit = isQuadratic
      ? _solveQuadraticFit(powerSums, yMoments)
      : _solveLinearFit(powerSums, yMoments);
  return (
    x: xFit.$1,
    y: yFit.$1,
    velocityX: xFit.$2,
    velocityY: yFit.$2,
    isDamped: false,
  );
}

/// 직선 정규방정식 > (절편, 기울기)
(double, double) _solveLinearFit(List<double> s, List<double> moments) {
  final double determinant = s[0] * s[2] - s[1] * s[1];
  return (
    (moments[0] * s[2] - s[1] * moments[1]) / determinant,
    (s[0] * moments[1] - s[1] * moments[0]) / determinant,
  );
}

/// 2차 정규방정식 크라메르 풀이 > (상수항, 1차항)
(double, double) _solveQuadraticFit(List<double> s, List<double> moments) {
  final double a = s[0], b = s[1], c = s[2], d = s[3], e = s[4];
  final double r0 = moments[0], r1 = moments[1], r2 = moments[2];
  final double determinant =
      a * (c * e - d * d) - b * (b * e - c * d) + c * (b * d - c * c);
  return (
    (r0 * (c * e - d * d) - b * (r1 * e - d * r2) + c * (r1 * d - c * r2)) /
        determinant,
    (a * (r1 * e - d * r2) - r0 * (b * e - c * d) + c * (b * r2 - c * r1)) /
        determinant,
  );
}
