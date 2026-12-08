import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/application/traced_compute.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/stage_time_limit.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_region_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_descent_searcher.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/projective_parabola.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';

/// 하강 재등장 읽기 (#177): 상승 끝 x 주변 세로 띠(화면 위쪽)를 원본 해상도·30fps 간격으로 묶음마다 읽음
/// 묶음마다 별도 isolate에서 후보 점 > 전체 순번으로 사슬 잇기 > 화면 px 점 (못 찾으면 빈 목록)
abstract final class FlightDescentReader {
  // 탐색 시간 (상승 끝 뒤 초)
  static const double searchSeconds = 4;
  // 띠: 상승 끝 x 양옆 반폭(px, 긴 변 1920 기준), 화면 위에서부터 높이 비율
  static const double halfBandWidthPixels = 260;
  static const double bandHeightRatio = 0.6;
  // 한 번에 점을 찾는 순번 수, 앞뒤 비교 거리(순번)
  static const int chunkSamples = 10;
  static const int neighborSamples = 2;
  // 추적 간격 목표 (초당 프레임 수)
  static const double sampledFramesPerSecond = 30;

  /// 상승 끝 프레임·x(px) > 하강 사슬 화면 px 점 (lastReadableFrame: 장면 컷 앞 마지막 프레임, 시간 상한은 묶음마다 확인)
  static Future<List<TimedPixelPoint>> findDescent({
    required SwingRegionSource regionSource,
    required SourceSize sourceSize,
    required SwingVideoInfo videoInfo,
    required AutoTrackRun run,
    required Duration chunkTimeout,
    required int riseEndFrame,
    required double riseEndX,
    required int lastReadableFrame,
    StageTimeLimit? timeLimit,
  }) async {
    final double fps = videoInfo.framesPerSecond;
    final int step = math.max(1, (fps / sampledFramesPerSecond).round());
    final int endFrame = math.min(
      lastReadableFrame,
      riseEndFrame + (searchSeconds * fps).round(),
    );
    // 점을 찾는 순번 1..lastSample (앞뒤 비교용 프레임이 구간 안에 있어야 함)
    final int lastSample = (endFrame - riseEndFrame) ~/ step - neighborSamples;
    if (lastSample < FlightDescentSearcher.minimumChainLength) {
      return const <TimedPixelPoint>[];
    }
    final double longSide = math
        .max(sourceSize.width, sourceSize.height)
        .toDouble();
    final PixelRegion? region = _bandRegion(sourceSize, riseEndX, longSide);
    if (region == null) return const <TimedPixelPoint>[];
    int toFrame(int sample) => riseEndFrame + sample * step;
    final Map<int, List<DescentDot>> dotsBySample = await _collectDots(
      (List<int> samples) => run.guard(
        regionSource.readRegionFrames(
          <int>[for (final int sample in samples) toFrame(sample)],
          videoInfo,
          region,
        ),
        chunkTimeout,
      ),
      run,
      timeLimit,
      lastSample: lastSample,
      longSide: longSide,
    );
    final List<DescentDot> chain = FlightDescentSearcher.linkChain(
      dotsBySample,
      frameLongSidePixels: longSide,
      entryMaximumY:
          sourceSize.height * FlightDescentSearcher.entryMaximumHeightRatio,
    );
    return FlightDescentSearcher.toFramePoints(
      chain,
      toSeconds: (int sample) => toFrame(sample) / fps,
      regionLeft: region.left,
      regionTop: region.top,
    );
  }

  /// 상승 끝 x 양옆 세로 띠 (화면 위쪽부터, 화면 밖이면 null)
  static PixelRegion? _bandRegion(
    SourceSize sourceSize,
    double riseEndX,
    double longSide,
  ) {
    final int halfWidth = (halfBandWidthPixels * longSide / 1920).round();
    final int left = math.max(0, riseEndX.round() - halfWidth);
    final int width =
        math.min(sourceSize.width, riseEndX.round() + halfWidth) - left;
    if (width <= 0) return null;
    return PixelRegion(
      left: left,
      top: 0,
      width: width,
      height: (sourceSize.height * bandHeightRatio).round(),
    );
  }

  /// 순번 1..lastSample 을 묶음(앞뒤 비교 여유 포함)으로 읽어 별도 isolate에서 후보 점 (읽기가 모자라면 거기까지)
  static Future<Map<int, List<DescentDot>>> _collectDots(
    Future<List<RegionFrame>> Function(List<int> samples) read,
    AutoTrackRun run,
    StageTimeLimit? timeLimit, {
    required int lastSample,
    required double longSide,
  }) async {
    final Map<int, List<DescentDot>> dotsBySample = <int, List<DescentDot>>{};
    for (int start = 1; start <= lastSample; start += chunkSamples) {
      final int end = math.min(lastSample, start + chunkSamples - 1);
      final int firstRead = start - neighborSamples;
      final List<int> samples = <int>[
        for (int sample = firstRead; sample <= end + neighborSamples; sample++)
          sample,
      ];
      final List<RegionFrame> frames = await read(samples);
      run.throwIfCancelled();
      timeLimit?.throwIfExceeded();
      if (frames.length != samples.length) break;
      dotsBySample.addAll(
        await tracedCompute(_findChunkDots, (
          firstSample: start,
          lastSample: end,
          firstReadSample: firstRead,
          brightness: <GrayFrame>[
            for (final RegionFrame frame in frames) frame.brightness,
          ],
          longSide: longSide,
        ), workName: 'descentDots'),
      );
    }
    return dotsBySample;
  }

  /// 별도 isolate: 묶음 순번마다 앞뒤 비교 후보 점
  static Map<int, List<DescentDot>> _findChunkDots(
    ({
      int firstSample,
      int lastSample,
      int firstReadSample,
      List<GrayFrame> brightness,
      double longSide,
    })
    input,
  ) => <int, List<DescentDot>>{
    for (int sample = input.firstSample; sample <= input.lastSample; sample++)
      sample: FlightDescentSearcher.findDots(
        sample: sample,
        previous:
            input.brightness[sample - neighborSamples - input.firstReadSample],
        current: input.brightness[sample - input.firstReadSample],
        next:
            input.brightness[sample + neighborSamples - input.firstReadSample],
        frameLongSidePixels: input.longSide,
      ),
  };
}
