import 'dart:math' as math;
import 'dart:typed_data';

import 'analysis_settings.dart';
import 'ball_departure_finder.dart';
import 'ball_presence_meter.dart';
import 'camera_shift_estimator.dart';
import 'gray_frame.dart';
import 'impact_sound_finder.dart';
import 'rest_ball.dart';
import 'rest_ball_finder.dart';

/// 거친 탐색 입력: 일정 간격으로 솎아 읽은 프레임과 오디오
class CoarseAnalysisInput {
  const CoarseAnalysisInput({
    required this.coarseFrames,
    required this.audio,
    required this.settings,
    required this.totalFrameCount,
  });

  final List<GrayFrame> coarseFrames;
  // 무음이면 null
  final AudioSamples? audio;
  final AnalysisSettings settings;
  // 영상 전체 프레임 수
  final int totalFrameCount;
}

/// 전 프레임으로 다시 읽을 구간: 프레임 번호 범위(포함)와 그 안의 사라짐
class DenseRange {
  const DenseRange({
    required this.firstFrameIndex,
    required this.lastFrameIndex,
    required this.departures,
    required this.startShiftX,
    required this.startShiftY,
  });

  final int firstFrameIndex;
  final int lastFrameIndex;
  final List<CoarseDeparture> departures;
  // 구간 시작 무렵의 흔들림 이동량 (보정 탐색 시작점)
  final int startShiftX;
  final int startShiftY;
}

/// 거친 탐색 결과: 흔들림 보정 기준 화소, 다시 읽을 구간, 소리 후보, 정지 공 수
class CoarseAnalysisResult {
  const CoarseAnalysisResult({
    required this.referencePixels,
    required this.denseRanges,
    required this.soundTransients,
    required this.restBallCount,
  });

  final Uint8List referencePixels;
  final List<DenseRange> denseRanges;
  final List<SoundTransient> soundTransients;
  final int restBallCount;
}

/// 거친 탐색: 흔들림 보정 > 정지 공 찾기 > 사라진 표본 구간 > 전 프레임으로 다시 읽을 구간
abstract final class CoarseAnalyzer {
  // 다시 읽을 구간 수 상한 (타구음이 가까운 구간 우선)
  static const int maximumDenseRangeCount = 3;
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

  static CoarseAnalysisResult analyze(CoarseAnalysisInput input) {
    final AnalysisSettings settings = input.settings;
    final Uint8List referencePixels = input.coarseFrames.first.pixels;
    // 흔들림 보정 (첫 프레임 기준, 직전 이동량에서 탐색 시작)
    final List<AlignedFrame> alignedFrames = <AlignedFrame>[];
    int shiftX = 0, shiftY = 0;
    for (final GrayFrame frame in input.coarseFrames) {
      final AlignedFrame aligned = CameraShiftEstimator.align(
        frame: frame,
        referencePixels: referencePixels,
        startShiftX: shiftX,
        startShiftY: shiftY,
      );
      shiftX = aligned.shiftX;
      shiftY = aligned.shiftY;
      alignedFrames.add(aligned);
    }
    final List<GrayFrame> stableFrames = <GrayFrame>[
      for (final AlignedFrame aligned in alignedFrames) aligned.frame,
    ];
    final List<SoundTransient> soundTransients = input.audio == null
        ? const <SoundTransient>[]
        : ImpactSoundFinder.find(input.audio!);
    // 정지 공마다 사라진 표본 구간
    final List<RestBall> restBalls = RestBallFinder.find(
      stableFrames,
      settings,
    );
    final List<DenseRange> ranges = <DenseRange>[];
    for (final RestBall restBall in restBalls) {
      final BallPresenceSeries? series = BallPresenceMeter.measure(
        stableFrames,
        restBall,
      );
      if (series == null) continue;
      final CoarseDeparture? departure = BallDepartureFinder.findCoarse(
        series: series,
        restBall: restBall,
        settings: settings,
      );
      if (departure == null) continue;
      final int missingIndex = departure.firstMissingCoarseIndex;
      final AlignedFrame lastPresentFrame = alignedFrames[missingIndex - 1];
      ranges.add(
        DenseRange(
          firstFrameIndex: math.max(
            (lastPresentFrame.frame.timeSeconds * settings.framesPerSecond)
                    .floor() -
                rangeMarginFrames,
            0,
          ),
          lastFrameIndex: math.min(
            (stableFrames[missingIndex].timeSeconds * settings.framesPerSecond)
                    .ceil() +
                settings.trackWindowFrames +
                rangeMarginFrames,
            input.totalFrameCount - 1,
          ),
          departures: <CoarseDeparture>[departure],
          startShiftX: lastPresentFrame.shiftX,
          startShiftY: lastPresentFrame.shiftY,
        ),
      );
    }
    return CoarseAnalysisResult(
      referencePixels: referencePixels,
      denseRanges: _selectRanges(
        _mergeOverlapping(ranges),
        soundTransients,
        settings,
      ),
      soundTransients: soundTransients,
      restBallCount: restBalls.length,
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

  /// 구간이 상한보다 많으면 타구음 점수가 높은 구간부터, 같으면 앞선 구간부터
  static List<DenseRange> _selectRanges(
    List<DenseRange> ranges,
    List<SoundTransient> soundTransients,
    AnalysisSettings settings,
  ) {
    if (ranges.length <= maximumDenseRangeCount) return ranges;
    double bestClickScore(DenseRange range) {
      double best = 0;
      for (final SoundTransient transient in soundTransients) {
        final double frameIndex =
            transient.timeSeconds * settings.framesPerSecond;
        if (frameIndex >= range.firstFrameIndex &&
            frameIndex <= range.lastFrameIndex) {
          best = math.max(best, transient.clickScore);
        }
      }
      return best;
    }

    final List<DenseRange> ranked = List<DenseRange>.of(ranges)
      ..sort((DenseRange first, DenseRange second) {
        final int byScore = bestClickScore(
          second,
        ).compareTo(bestClickScore(first));
        return byScore != 0
            ? byScore
            : first.firstFrameIndex.compareTo(second.firstFrameIndex);
      });
    return ranked.sublist(0, maximumDenseRangeCount);
  }
}
