import 'dart:math' as math;

import 'analysis_settings.dart';
import 'ball_departure_finder.dart';
import 'ball_presence_meter.dart';
import 'camera_shift_estimator.dart';
import 'gray_frame.dart';
import 'rest_ball.dart';
import 'rest_ball_linker.dart';
import 'rest_ball_prior_scorer.dart';

/// 거친 탐색 입력: 묶음 처리로 얻은 보정 프레임·창별 공 모양
class CoarseAnalysisInput {
  const CoarseAnalysisInput({
    required this.alignedFrames,
    required this.shapesByWindow,
    required this.settings,
    required this.totalFrameCount,
  });

  final List<AlignedFrame> alignedFrames;
  final List<List<BallShape>> shapesByWindow;
  final AnalysisSettings settings;
  // 영상 전체 프레임 수
  final int totalFrameCount;
}

/// 전 프레임으로 다시 읽을 구간: 프레임 번호 범위(포함)와 그 안의 사라짐
class DenseRange {
  const DenseRange({
    required this.firstFrameIndex,
    required this.lastFrameIndex,
    required this.trackingLastFrameIndex,
    required this.departures,
    required this.startShiftX,
    required this.startShiftY,
  });

  final int firstFrameIndex;
  final int lastFrameIndex;
  // 끝까지 추적용으로 더 읽는 마지막 프레임 번호 (포함, 판정은 lastFrameIndex까지만 봄)
  final int trackingLastFrameIndex;
  final List<CoarseDeparture> departures;
  // 구간 시작 무렵의 흔들림 이동량 (보정 탐색 시작점)
  final int startShiftX;
  final int startShiftY;
}

/// 거친 탐색 결과: 다시 읽을 구간과 정지 공 수
class CoarseAnalysisResult {
  const CoarseAnalysisResult({
    required this.denseRanges,
    required this.restBallCount,
  });

  final List<DenseRange> denseRanges;
  final int restBallCount;
}

/// 거친 탐색 마무리: 창별 공 모양 연결 > 정지 구간 끝에서 사라짐 확인 > 전 프레임으로 다시 읽을 구간
abstract final class CoarseAnalyzer {
  // 다시 읽을 구간 수 상한 (정지 공 사전 점수가 높은 구간 우선)
  static const int maximumDenseRangeCount = 8;
  // 거친 탐색에서 기준 위치 주변을 옮겨 보는 범위 (픽셀): 표본 간격 0.1초 사이 보정 오차가 2px까지 튐 (#62)
  static const int coarseSearchRadiusPixels = 2;
  // 구간 앞뒤 여유 프레임 수 (3프레임 차분과 갑자기 사라짐 확인용)
  static const int rangeMarginFrames = 2;

  /// 거친 탐색에서 읽을 프레임 번호 목록
  static List<int> listCoarseFrameIndices({
    required AnalysisSettings settings,
    required int totalFrameCount,
  }) {
    final List<int> frameIndices = <int>[];
    for (int sampleIndex = 0; ; sampleIndex++) {
      final int frameIndex =
          (sampleIndex *
                  settings.coarseIntervalSeconds *
                  settings.framesPerSecond)
              .round();
      if (frameIndex >= totalFrameCount) break;
      if (frameIndices.isEmpty || frameIndices.last != frameIndex) {
        frameIndices.add(frameIndex);
      }
    }
    return frameIndices;
  }

  /// 거친 탐색: 정지 공 연결 > 공마다 다시 읽을 구간 > 겹침 병합 > 상한 선별 (약한 근거 공은 남는 자리)
  static CoarseAnalysisResult analyze(CoarseAnalysisInput input) {
    final List<GrayFrame> stableFrames = <GrayFrame>[
      for (final AlignedFrame aligned in input.alignedFrames) aligned.frame,
    ];
    final List<RestBall> restBalls = RestBallLinker.link(
      input.shapesByWindow,
      input.settings,
    );
    List<DenseRange> findRanges({required bool isWeaklySupported}) =>
        _mergeOverlapping(<DenseRange>[
          for (final RestBall restBall in restBalls)
            if (restBall.isWeaklySupported == isWeaklySupported)
              ?_findDenseRange(restBall, input, stableFrames),
        ]);
    final List<DenseRange> ranges = _selectRanges(
      findRanges(isWeaklySupported: false),
      input,
    );
    // 약한 근거 구간은 남는 자리만, 따로 읽음 (기준 공의 구간·판정은 그대로)
    return CoarseAnalysisResult(
      denseRanges: <DenseRange>[
        ...ranges,
        ...findRanges(
          isWeaklySupported: true,
        ).take(maximumDenseRangeCount - ranges.length),
      ],
      restBallCount: restBalls.length,
    );
  }

  /// 정지 공 하나 > 사라진 뒤 다시 읽을 구간 (끝까지 정지, 그 자리에 그대로, 사라짐 없음이면 null)
  static DenseRange? _findDenseRange(
    RestBall restBall,
    CoarseAnalysisInput input,
    List<GrayFrame> stableFrames,
  ) {
    final AnalysisSettings settings = input.settings;
    const int windowFrames = AnalysisSettings.restWindowFrames;
    // 끝까지 정지해 있던 물체는 사라진 적이 없음
    if (restBall.endCoarseIndex + 1 >= stableFrames.length) return null;
    // 정지 구간 끝 주변만 측정 (물체가 수백 개여도 전체 프레임을 보지 않음)
    final int seriesStart = math.max(
      restBall.endCoarseIndex - 2 * windowFrames,
      restBall.firstCoarseIndex,
    );
    final int seriesEnd = math.min(
      restBall.endCoarseIndex +
          windowFrames +
          settings.coarseDepartureHoldFrames +
          1,
      stableFrames.length,
    );
    if (_isStillInPlace(stableFrames, restBall, seriesStart, seriesEnd)) {
      return null;
    }
    final BallPresenceSeries? series = BallPresenceMeter.measure(
      stableFrames.sublist(seriesStart, seriesEnd),
      restBall,
      searchRadius: coarseSearchRadiusPixels,
      maximumDriftPixels: BallPresenceMeter.swingDriftPixels,
    );
    if (series == null) return null;
    final CoarseDeparture? departure = BallDepartureFinder.findCoarse(
      series: series,
      restBall: restBall,
      seriesStartCoarseIndex: seriesStart,
      baselineFrameCount: windowFrames,
      settings: settings,
    );
    if (departure == null) return null;
    return _toDenseRange(departure, input, stableFrames);
  }

  /// 빠른 확인: 정지 구간이 끝난 뒤에도 그 자리에 그대로 있는지 (탐색이 잠깐 놓친 물체 걸러냄)
  static bool _isStillInPlace(
    List<GrayFrame> stableFrames,
    RestBall restBall,
    int seriesStart,
    int seriesEnd,
  ) {
    final BallPresenceSeries? glance = BallPresenceMeter.measure(
      <GrayFrame>[stableFrames[seriesStart], stableFrames[seriesEnd - 1]],
      restBall,
      searchRadius: coarseSearchRadiusPixels,
      maximumDriftPixels: BallPresenceMeter.swingDriftPixels,
    );
    return glance == null ||
        glance.presence[1] >=
            BallDepartureFinder.missingPresenceRatio *
                math.max(glance.presence[0], 1);
  }

  /// 사라짐 > 전 프레임으로 읽을 구간 (앞뒤 여유 프레임, 추적용 뒤쪽 끝 포함, 영상 범위로 제한)
  static DenseRange _toDenseRange(
    CoarseDeparture departure,
    CoarseAnalysisInput input,
    List<GrayFrame> stableFrames,
  ) {
    final AnalysisSettings settings = input.settings;
    final int missingIndex = departure.firstMissingCoarseIndex;
    final AlignedFrame lastPresentFrame = input.alignedFrames[missingIndex - 1];
    final int lastFrameIndex = math.min(
      (stableFrames[missingIndex].timeSeconds * settings.framesPerSecond)
              .ceil() +
          settings.trackWindowFrames +
          rangeMarginFrames,
      input.totalFrameCount - 1,
    );
    return DenseRange(
      firstFrameIndex: math.max(
        (lastPresentFrame.frame.timeSeconds * settings.framesPerSecond)
                .floor() -
            rangeMarginFrames,
        0,
      ),
      lastFrameIndex: lastFrameIndex,
      trackingLastFrameIndex: math.min(
        lastFrameIndex + settings.trackingTailFrames,
        input.totalFrameCount - 1,
      ),
      departures: <CoarseDeparture>[departure],
      startShiftX: lastPresentFrame.shiftX,
      startShiftY: lastPresentFrame.shiftY,
    );
  }

  /// 겹치는 구간을 하나로 (사라짐은 합침)
  static List<DenseRange> _mergeOverlapping(List<DenseRange> ranges) {
    final List<DenseRange> sorted = List<DenseRange>.of(ranges)
      ..sort(
        (DenseRange first, DenseRange second) =>
            first.firstFrameIndex.compareTo(second.firstFrameIndex),
      );
    final List<DenseRange> merged = <DenseRange>[];
    for (final DenseRange range in sorted) {
      if (merged.isNotEmpty &&
          range.firstFrameIndex <= merged.last.lastFrameIndex) {
        final DenseRange previous = merged.removeLast();
        merged.add(
          DenseRange(
            firstFrameIndex: previous.firstFrameIndex,
            lastFrameIndex: math.max(
              previous.lastFrameIndex,
              range.lastFrameIndex,
            ),
            trackingLastFrameIndex: math.max(
              previous.trackingLastFrameIndex,
              range.trackingLastFrameIndex,
            ),
            departures: <CoarseDeparture>[
              ...previous.departures,
              ...range.departures,
            ],
            startShiftX: previous.startShiftX,
            startShiftY: previous.startShiftY,
          ),
        );
      } else {
        merged.add(range);
      }
    }
    return merged;
  }

  /// 구간이 상한보다 많으면 정지 공 사전 점수가 높은 구간부터, 같으면 앞선 구간부터 (소리 무관)
  static List<DenseRange> _selectRanges(
    List<DenseRange> ranges,
    CoarseAnalysisInput input,
  ) {
    if (ranges.length <= maximumDenseRangeCount) return ranges;
    final List<RestBall> departedBalls = <RestBall>[
      for (final DenseRange range in ranges)
        for (final CoarseDeparture departure in range.departures)
          departure.restBall,
    ];
    final double medianDiameter = RestBallPriorScorer.medianDiameter(
      departedBalls,
    );
    final GrayFrame firstFrame = input.alignedFrames.first.frame;
    double bestPriorScore(DenseRange range) {
      double best = 0;
      for (final CoarseDeparture departure in range.departures) {
        final RestBall restBall = departure.restBall;
        best = math.max(
          best,
          RestBallPriorScorer.score(
            restBall: restBall,
            medianDiameter: medianDiameter,
            restSeconds:
                (restBall.endCoarseIndex - restBall.firstCoarseIndex) *
                input.settings.coarseIntervalSeconds,
            frameWidth: firstFrame.width,
            frameHeight: firstFrame.height,
          ),
        );
      }
      return best;
    }

    final List<DenseRange> ranked = List<DenseRange>.of(ranges)
      ..sort((DenseRange first, DenseRange second) {
        final int byScore = bestPriorScore(
          second,
        ).compareTo(bestPriorScore(first));
        return byScore != 0
            ? byScore
            : first.firstFrameIndex.compareTo(second.firstFrameIndex);
      });
    return ranked.sublist(0, maximumDenseRangeCount);
  }
}
