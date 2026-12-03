import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_recorder.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/coarse_analyzer.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';

/// 구간 프레임 읽기: 사라진 구간 + 끝까지 추적용 뒤쪽을 묶음 단위로 읽음
/// 읽기 실패·프레임 수 불일치는 그 구간만 포기하고 진단에 기록
abstract final class DenseRangeReader {
  // 로그 접두사
  static const String _logTag = 'auto track analyze';
  // 촘촘한 읽기 묶음 크기
  static const int denseChunkFrames = 12;

  /// 한 구간의 전 프레임 읽기: 판정 구간 + 끝까지 추적용 뒤쪽 프레임. 읽기에 실패하면 그 구간만 포기(null)
  static Future<List<GrayFrame>?> readOrNull(
    SwingFrameSource frameSource,
    DenseRange range,
    SwingVideoInfo videoInfo,
    AutoTrackRun run,
    AnalysisDiagnosticsRecorder diagnostics,
    Duration chunkTimeout,
    ValueChanged<double> onRangeProgress,
  ) async {
    final List<int> frameIndices = <int>[
      for (
        int frameIndex = range.firstFrameIndex;
        frameIndex <= range.trackingLastFrameIndex;
        frameIndex++
      )
        frameIndex,
    ];
    final List<GrayFrame> frames = <GrayFrame>[];
    try {
      for (
        int chunkStart = 0;
        chunkStart < frameIndices.length;
        chunkStart += denseChunkFrames
      ) {
        final int chunkEnd = _min(
          chunkStart + denseChunkFrames,
          frameIndices.length,
        );
        frames.addAll(
          await run.guard(
            frameSource.readGrayFrames(
              frameIndices.sublist(chunkStart, chunkEnd),
              videoInfo,
            ),
            chunkTimeout,
          ),
        );
        onRangeProgress(chunkEnd / frameIndices.length);
      }
    } on AutoTrackCancelledException {
      rethrow;
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'range skipped : frames=${range.firstFrameIndex}-${range.trackingLastFrameIndex}',
        error: error,
      );
      diagnostics.recordRangeReadProblem(
        firstFrameIndex: range.firstFrameIndex,
        lastFrameIndex: range.trackingLastFrameIndex,
        requestedCount: frameIndices.length,
        readCount: frames.length,
        error: error,
      );
      return null;
    }
    if (frames.length != frameIndices.length) {
      AppLogger.warning(
        _logTag,
        'range frame count mismatch : requested=${frameIndices.length} read=${frames.length}',
      );
      diagnostics.recordRangeReadProblem(
        firstFrameIndex: range.firstFrameIndex,
        lastFrameIndex: range.trackingLastFrameIndex,
        requestedCount: frameIndices.length,
        readCount: frames.length,
      );
      return null;
    }
    return frames;
  }

  static int _min(int first, int second) => first < second ? first : second;
}
