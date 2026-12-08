import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/application/traced_compute.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_recorder.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/sound_analysis_stage.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/camera_shift_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/coarse_analyzer.dart';
import 'package:ballpen_shot/features/auto_track/domain/coarse_chunk_scanner.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_finder.dart';

/// 거친 탐색 단계: 솎아 읽으며 묶음마다 정지 공 모양 탐색(isolate) > 정지 공 확정·분석 구간 선정(isolate)
abstract final class CoarseScanStage {
  // 솎아 읽기 묶음 크기 (정지 판정 창 3장의 배수, 진행률 갱신과 취소 확인 단위)
  static const int coarseChunkFrames = 15;
  // 진행률 중 솎아 읽기+탐색의 끝
  static const double coarseProgressEnd = 0.7;

  /// 0단계: 일정 간격으로 솎아 읽으며 묶음마다 흔들림 보정 + 정지 공 모양 탐색
  static Future<CoarseScan> scanFrames(
    SwingFrameSource frameSource,
    SwingVideoInfo videoInfo,
    AnalysisSettings settings,
    AutoTrackRun run,
    Duration chunkTimeout, {
    double progressStart = SoundAnalysisStage.soundProgressEnd,
  }) async {
    final List<AlignedFrame> alignedFrames = <AlignedFrame>[];
    final List<List<BallShape>> shapesByWindow = <List<BallShape>>[];
    final List<int> frameIndices = CoarseAnalyzer.listCoarseFrameIndices(
      settings: settings,
      totalFrameCount: videoInfo.totalFrameCount,
    );
    Uint8List? referencePixels;
    for (
      int chunkStart = 0;
      chunkStart < frameIndices.length;
      chunkStart += coarseChunkFrames
    ) {
      final int chunkEnd = math.min(
        chunkStart + coarseChunkFrames,
        frameIndices.length,
      );
      run.report(
        AutoTrackStage.findingBall,
        progressStart +
            (coarseProgressEnd - progressStart) *
                chunkStart /
                frameIndices.length,
      );
      final List<GrayFrame> chunkFrames = await _readChunk(
        frameSource,
        videoInfo,
        run,
        frameIndices.sublist(chunkStart, chunkEnd),
        chunkStart,
        chunkTimeout,
      );
      referencePixels ??= chunkFrames.first.pixels;
      final Uint8List chunkReferencePixels = referencePixels;
      final CoarseChunkResult chunkResult = await run.timeStage(
        'coarseScan',
        () => tracedCompute(
          CoarseChunkScanner.scan,
          CoarseChunkInput(
            frames: chunkFrames,
            referencePixels: chunkReferencePixels,
            startShiftX: alignedFrames.isEmpty ? 0 : alignedFrames.last.shiftX,
            startShiftY: alignedFrames.isEmpty ? 0 : alignedFrames.last.shiftY,
          ),
          workName: 'coarseScan',
        ),
      );
      alignedFrames.addAll(chunkResult.alignedFrames);
      shapesByWindow.addAll(chunkResult.shapesByWindow);
    }
    return CoarseScan(
      frameIndices: frameIndices,
      alignedFrames: alignedFrames,
      shapesByWindow: shapesByWindow,
      referencePixels: referencePixels,
    );
  }

  /// 솎아 읽기 묶음 하나 읽기 (빈 결과면 실패)
  static Future<List<GrayFrame>> _readChunk(
    SwingFrameSource frameSource,
    SwingVideoInfo videoInfo,
    AutoTrackRun run,
    List<int> chunkFrameIndices,
    int chunkStart,
    Duration chunkTimeout,
  ) async {
    final List<GrayFrame> chunkFrames = await run.timeStage(
      'coarseRead',
      () => run.guard(
        frameSource.readGrayFrames(chunkFrameIndices, videoInfo),
        chunkTimeout,
      ),
    );
    if (chunkFrames.isEmpty) {
      AppLogger.error(
        autoTrackAnalyzeLogTag,
        'frame read returned nothing : chunkStart=$chunkStart',
      );
      throw const AutoTrackFailedException('frame read returned nothing');
    }
    return chunkFrames;
  }

  /// 거친 탐색 마무리: 정지 공 확정 > 전 프레임 분석할 구간 선정
  static Future<CoarseAnalysisResult> finish(
    CoarseScan coarseScan,
    AnalysisSettings settings,
    SwingVideoInfo videoInfo,
    AutoTrackRun run,
    AnalysisDiagnosticsRecorder diagnostics,
  ) async {
    run.report(AutoTrackStage.confirmingImpact, coarseProgressEnd);
    final CoarseAnalysisResult coarseResult = await run.timeStage(
      'coarseFinish',
      () => tracedCompute(
        CoarseAnalyzer.analyze,
        CoarseAnalysisInput(
          alignedFrames: coarseScan.alignedFrames,
          shapesByWindow: coarseScan.shapesByWindow,
          settings: settings,
          totalFrameCount: videoInfo.totalFrameCount,
        ),
        workName: 'coarseAnalyze',
      ),
    );
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'coarse done : frames=${coarseScan.frameIndices.length}'
      ' restBalls=${coarseResult.restBallCount}'
      ' ranges=${coarseResult.denseRanges.length}',
    );
    diagnostics.recordCoarse(
      frameCount: coarseScan.frameIndices.length,
      restBallCount: coarseResult.restBallCount,
      rangeCount: coarseResult.denseRanges.length,
    );
    return coarseResult;
  }
}

/// 솎아 읽기 결과: 읽은 프레임 번호, 보정된 프레임, 창별 공 모양, 첫 프레임 기준 픽셀
class CoarseScan {
  const CoarseScan({
    required this.frameIndices,
    required this.alignedFrames,
    required this.shapesByWindow,
    required this.referencePixels,
  });

  final List<int> frameIndices;
  final List<AlignedFrame> alignedFrames;
  final List<List<BallShape>> shapesByWindow;
  final Uint8List? referencePixels;
}
