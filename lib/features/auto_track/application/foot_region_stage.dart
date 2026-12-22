import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/application/traced_compute.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_recorder.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/sound_analysis_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/vanished_ball_stage.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_region_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/foot_region_locator.dart';
import 'package:ballpen_shot/features/auto_track/domain/foot_roi_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_window.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/vanished_ball.dart';
import 'package:ballpen_shot/features/auto_track/domain/vanished_ball_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/vanished_ball_input.dart';

/// 발밑 영역 단계: 타구음 후보 구간 > 저해상도로 골퍼·정렬 > 원본 해상도 영역에서 사라진 공 > 발사 추적
/// 원본 해상도를 읽지 못하는 소스·타구음 없음·읽기 실패는 빈 결과 (저해상도 전체 탐색으로 대체)
abstract final class FootRegionStage {
  // 진행률 중 이 단계 탐색의 끝
  static const double progressEnd = VanishedBallStage.progressStart;
  // 저해상도를 한 번에 읽는 프레임 수 (원본 영역은 구간 단위로 요청, 소스가 나눠 읽음)
  static const int motionChunkFrames = 15;

  static Future<List<ImpactCandidate>> analyze({
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AnalysisSettings settings,
    required SoundAnalysis sound,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
    required Duration chunkTimeout,
  }) async {
    if (frameSource is! SwingRegionSource) return const <ImpactCandidate>[];
    final List<ImpactWindow> windows = ImpactWindow.fromSounds(
      transients: sound.impactSounds,
      framesPerSecond: videoInfo.framesPerSecond,
      totalFrameCount: videoInfo.totalFrameCount,
      videoStartSeconds: videoInfo.videoStartSeconds,
    );
    if (windows.isEmpty) return const <ImpactCandidate>[];
    try {
      final _Reader reader = _Reader(
        frameSource,
        frameSource as SwingRegionSource,
        videoInfo,
        run,
        chunkTimeout,
      );
      final SourceSize size = await run.guard(
        reader.regionSource.readSourceSize(),
        chunkTimeout,
      );
      Future<List<ImpactCandidate>> judge(List<ImpactWindow> targets) async {
        final List<VanishedBall> balls = await _findBalls(
          reader,
          targets,
          size,
        );
        diagnostics.recordFootRegion(
          windowCount: targets.length,
          ballCount: balls.length,
        );
        for (final VanishedBall ball in balls) {
          AppLogger.info(
            autoTrackAnalyzeLogTag,
            'foot ball : ${ball.describe()}',
          );
        }
        AppLogger.info(
          autoTrackAnalyzeLogTag,
          'foot region done : windows=${targets.length} vanished=${balls.length}',
        );
        return VanishedBallStage.analyze(
          balls: balls,
          sourceSize: size,
          frameSource: frameSource,
          videoInfo: videoInfo,
          settings: settings,
          sound: sound,
          run: run,
          diagnostics: diagnostics,
          chunkTimeout: chunkTimeout,
        );
      }

      final List<ImpactCandidate> first = await judge(windows);
      if (first.any(_hasLaunch)) return first;
      // 발사 타구 없음: 큰 잡음에 밀린 타구음 구간을 한 번 더 판정 (#380)
      final List<ImpactWindow> suppressed = ImpactWindow.fromSuppressedSounds(
        transients: sound.impactSounds,
        framesPerSecond: videoInfo.framesPerSecond,
        totalFrameCount: videoInfo.totalFrameCount,
        videoStartSeconds: videoInfo.videoStartSeconds,
      );
      if (suppressed.isEmpty) return first;
      final List<ImpactCandidate> retried = await judge(suppressed);
      return retried.any(_hasLaunch) ? retried : first;
    } on AutoTrackCancelledException {
      rethrow;
    } catch (error) {
      AppLogger.warning(
        autoTrackAnalyzeLogTag,
        'foot region skipped',
        error: error,
      );
      return const <ImpactCandidate>[];
    }
  }

  static bool _hasLaunch(ImpactCandidate candidate) =>
      candidate.kind == ImpactCandidateKind.ballLaunch;

  /// 골퍼·정렬(저해상도) > 구간별 원본 영역 판정 > 시간순 사라진 공
  static Future<List<VanishedBall>> _findBalls(
    _Reader reader,
    List<ImpactWindow> windows,
    SourceSize size,
  ) async {
    final AutoTrackRun run = reader.run;
    run.report(AutoTrackStage.findingBall, SoundAnalysisStage.soundProgressEnd);
    final Map<int, GrayFrame> motionFrames = await run.timeStage(
      'footMotionRead',
      () => reader.readMotionFrames(windows, size),
    );
    // 구간마다 별도 isolate에서 동시에 정렬
    final List<FootRegion?> located = await run.timeStage(
      'footAlign',
      () => Future.wait(<Future<FootRegion?>>[
        for (final ImpactWindow window in windows)
          tracedCompute(
            FootRegionLocator.locate,
            FootRegionInput(
              window: window,
              motionFrames: <GrayFrame>[
                for (final int frame in window.frames) motionFrames[frame]!,
              ],
              sourceWidth: size.width,
              sourceHeight: size.height,
              framesPerSecond: reader.videoInfo.framesPerSecond,
            ),
            workName: 'footLocate',
          ),
      ]),
    );
    final List<FootRegion> regions = located.nonNulls.toList();
    for (final FootRegion region in regions) {
      run.zeroShotTrace.addFootArea(
        left: region.area.left,
        top: region.area.top,
        width: region.area.width,
        height: region.area.height,
      );
    }
    final List<VanishedBall> balls = <VanishedBall>[];
    // 동시 판정 구간 수는 메모리 예산 등급 (#223, 묶음마다 다시 읽음, 결과는 구간 순서대로 모음)
    int start = 0;
    while (start < regions.length) {
      final int concurrentRegions =
          run.memoryBudgetSettings.concurrentFootRegionCount;
      run.report(
        AutoTrackStage.confirmingImpact,
        SoundAnalysisStage.soundProgressEnd +
            (progressEnd - SoundAnalysisStage.soundProgressEnd) *
                start /
                regions.length,
      );
      final List<VanishedBall?> found = await run.timeStage(
        'footRegion',
        () => Future.wait(<Future<VanishedBall?>>[
          for (final FootRegion region in regions.sublist(
            start,
            math.min(start + concurrentRegions, regions.length),
          ))
            _judgeRegion(reader, region),
        ]),
      );
      balls.addAll(found.nonNulls);
      start += concurrentRegions;
    }
    return balls;
  }

  /// 구간 하나: 원본 해상도 영역 읽기 > 별도 isolate에서 사라진 공 판정
  static Future<VanishedBall?> _judgeRegion(
    _Reader reader,
    FootRegion region,
  ) async => tracedCompute(
    VanishedBallFinder.findBest,
    VanishedBallInput(
      region: region,
      frames: await reader.readRegionFrames(region),
      framesPerSecond: reader.videoInfo.framesPerSecond,
    ),
    workName: 'footVanishedBall',
  );
}

/// 발밑 영역 단계의 읽기: 묶음마다 취소 확인과 시간 제한
class _Reader {
  const _Reader(
    this.frameSource,
    this.regionSource,
    this.videoInfo,
    this.run,
    this.chunkTimeout,
  );

  final SwingFrameSource frameSource;
  final SwingRegionSource regionSource;
  final SwingVideoInfo videoInfo;
  final AutoTrackRun run;
  final Duration chunkTimeout;

  /// 후보 구간 프레임(겹치면 한 번)의 저해상도 회색
  Future<Map<int, GrayFrame>> readMotionFrames(
    List<ImpactWindow> windows,
    SourceSize size,
  ) async {
    final List<int> frameIndices = <int>{
      for (final ImpactWindow window in windows) ...window.frames,
    }.toList()..sort();
    final SwingVideoInfo motionInfo = SwingVideoInfo(
      framesPerSecond: videoInfo.framesPerSecond,
      durationSeconds: videoInfo.durationSeconds,
      analysisWidth: size.width ~/ FootRoiSettings.motionScale,
      analysisHeight: size.height ~/ FootRoiSettings.motionScale,
    );
    final List<GrayFrame> frames = await _readChunks(
      frameIndices,
      chunkFrames: FootRegionStage.motionChunkFrames,
      read: (List<int> chunk) => frameSource.readGrayFrames(chunk, motionInfo),
    );
    return Map<int, GrayFrame>.fromIterables(frameIndices, frames);
  }

  Future<List<RegionFrame>> readRegionFrames(FootRegion region) => _readChunks(
    region.window.frames,
    chunkFrames: region.window.frameCount,
    read: (List<int> chunk) =>
        regionSource.readRegionFrames(chunk, videoInfo, region.readArea),
  );

  /// 묶음 단위 읽기 (묶음마다 시간 제한, 프레임 수가 다르면 실패)
  Future<List<T>> _readChunks<T>(
    List<int> frameIndices, {
    required int chunkFrames,
    required Future<List<T>> Function(List<int> chunk) read,
  }) async {
    final List<T> frames = <T>[];
    for (int start = 0; start < frameIndices.length; start += chunkFrames) {
      frames.addAll(
        await run.guard(
          read(
            frameIndices.sublist(
              start,
              math.min(start + chunkFrames, frameIndices.length),
            ),
          ),
          chunkTimeout,
        ),
      );
    }
    if (frames.length != frameIndices.length) {
      throw const AutoTrackFailedException('frame count mismatch');
    }
    return frames;
  }
}
