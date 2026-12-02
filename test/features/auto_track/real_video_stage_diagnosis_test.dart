import 'dart:io';
import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_departure_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/coarse_analyzer.dart';
import 'package:ballpen_shot/features/auto_track/domain/camera_shift_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/coarse_chunk_scanner.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_finder.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ffmpeg_swing_source.dart';

// 단계 진단 도구: 거친 탐색 단계(정지 공 > 사라짐 > 다시 읽을 구간)를 정답 시각 주변으로 출력
// 실제 영상 폴더(labels.csv)를 가리키는 환경 변수. 없으면 건너뜀
const String _videoDirectoryVariable = 'AUTO_TRACK_REAL_VIDEO_DIRECTORY';
const String _filterVariable = 'AUTO_TRACK_FILE_FILTER';
// 영상별 실제 공 위치(분석 해상도 픽셀): "파일명일부:x:y" 쉼표 목록. 있으면 그 근처만 출력
const String _ballPointsVariable = 'AUTO_TRACK_BALL_POINTS';
// 정답 시각 기준 정지 끝 표본을 보는 범위 (초)
const double _restEndLeadSeconds = 1.2;
const double _restEndLagSeconds = 0.6;
// 실제 공과 같은 물체로 보는 거리 (픽셀)
const double _ballPointTolerancePixels = 6;

/// 환경 변수 > 파일명 일부별 공 위치
Map<String, (double, double)> _readBallPoints() => <String, (double, double)>{
  for (final String entry
      in (Platform.environment[_ballPointsVariable] ?? '').split(','))
    if (entry.split(':').length == 3)
      entry.split(':')[0]: (
        double.parse(entry.split(':')[1]),
        double.parse(entry.split(':')[2]),
      ),
};

void main() {
  final String? videoDirectory = Platform.environment[_videoDirectoryVariable];

  test(
    '실제 영상 거친 탐색 단계 진단 출력',
    () async {
      final List<String> labelLines = File('$videoDirectory/labels.csv')
          .readAsLinesSync()
          .skip(1)
          .where((String line) => line.isNotEmpty)
          .toList();
      for (final String labelLine in labelLines) {
        final List<String> fields = labelLine.split(',');
        if (fields.length < 3 || fields[2].trim().isEmpty) continue;
        if (!fields[0].contains(Platform.environment[_filterVariable] ?? '')) {
          continue;
        }
        await _diagnoseVideo(
          '$videoDirectory/${fields[0]}',
          double.parse(fields[2]),
        );
      }
    },
    skip: videoDirectory == null ? '$_videoDirectoryVariable 미지정' : false,
    timeout: const Timeout(Duration(minutes: 30)),
  );
}

/// 영상 하나: 거친 표본 읽기 > 묶음 탐색 > 정지 공 연결 > 구간 선정 결과 출력
Future<void> _diagnoseVideo(String videoPath, double truthSeconds) async {
  final FfmpegSwingSource source = await FfmpegSwingSource.open(
    videoPath,
    isJpegRoundTrip: true,
  );
  final SwingVideoInfo videoInfo = await source.readVideoInfo();
  final AnalysisSettings settings = AnalysisSettings.fromVideo(
    framesPerSecond: videoInfo.framesPerSecond,
    durationSeconds: videoInfo.durationSeconds,
  );
  final List<int> frameIndices = CoarseAnalyzer.listCoarseFrameIndices(
    settings: settings,
    totalFrameCount: videoInfo.totalFrameCount,
  );
  final List<GrayFrame> coarseFrames = await source.readGrayFrames(
    frameIndices,
    videoInfo,
  );
  final CoarseAnalysisInput input = _scanInChunks(
    coarseFrames,
    settings,
    videoInfo,
  );
  final List<RestBall> restBalls = RestBallFinder.link(
    input.shapesByWindow,
    settings,
  );
  final CoarseAnalysisResult result = CoarseAnalyzer.analyze(input);
  double toSeconds(int coarseIndex) =>
      coarseIndex * settings.coarseIntervalSeconds;
  final String fileName = videoPath.split('/').last;
  final (double, double)? ballPoint = _readBallPoints().entries
      .where(
        (MapEntry<String, (double, double)> entry) =>
            fileName.contains(entry.key),
      )
      .map((MapEntry<String, (double, double)> entry) => entry.value)
      .firstOrNull;
  bool isNearBall(RestBall restBall) =>
      ballPoint == null ||
      math.sqrt(
            math.pow(restBall.centerX - ballPoint.$1, 2) +
                math.pow(restBall.centerY - ballPoint.$2, 2),
          ) <=
          _ballPointTolerancePixels;
  // ignore: avoid_print
  print(
    '=== ${videoPath.split('/').last} truth=$truthSeconds'
    ' size=${videoInfo.analysisWidth}x${videoInfo.analysisHeight}'
    ' restBalls=${restBalls.length} ranges=${result.denseRanges.length}',
  );
  for (final RestBall restBall in restBalls) {
    final double endSeconds = toSeconds(restBall.endCoarseIndex);
    final bool isNearTruthTime =
        endSeconds >= truthSeconds - _restEndLeadSeconds &&
        endSeconds <= truthSeconds + _restEndLagSeconds;
    if (ballPoint == null ? !isNearTruthTime : !isNearBall(restBall)) {
      continue;
    }
    // ignore: avoid_print
    print(
      '  rest (${restBall.centerX.toStringAsFixed(0)},${restBall.centerY.toStringAsFixed(0)})'
      ' d=${restBall.diameter.toStringAsFixed(1)}'
      ' ${toSeconds(restBall.firstCoarseIndex).toStringAsFixed(1)}-${endSeconds.toStringAsFixed(1)}s',
    );
  }
  for (final DenseRange range in result.denseRanges) {
    for (final CoarseDeparture departure in range.departures) {
      if (!isNearBall(departure.restBall)) continue;
      // ignore: avoid_print
      print(
        '  range ${range.firstFrameIndex}-${range.lastFrameIndex}'
        ' (${(range.firstFrameIndex / settings.framesPerSecond).toStringAsFixed(2)}s)'
        ' ball=(${departure.restBall.centerX.toStringAsFixed(0)},${departure.restBall.centerY.toStringAsFixed(0)})'
        ' d=${departure.restBall.diameter.toStringAsFixed(1)}',
      );
    }
  }
}

/// 앱과 같은 묶음 크기로 흔들림 보정 + 창별 공 모양 탐색
CoarseAnalysisInput _scanInChunks(
  List<GrayFrame> coarseFrames,
  AnalysisSettings settings,
  SwingVideoInfo videoInfo,
) {
  final CoarseAnalysisInput empty = CoarseAnalysisInput(
    alignedFrames: const [],
    shapesByWindow: const [],
    settings: settings,
    totalFrameCount: videoInfo.totalFrameCount,
  );
  final List<CoarseChunkResult> chunkResults = <CoarseChunkResult>[];
  const int chunkFrames = AutoTrackService.coarseChunkFrames;
  for (
    int chunkStart = 0;
    chunkStart < coarseFrames.length;
    chunkStart += chunkFrames
  ) {
    final CoarseChunkResult? previous = chunkResults.lastOrNull;
    chunkResults.add(
      CoarseChunkScanner.scan(
        CoarseChunkInput(
          frames: coarseFrames.sublist(
            chunkStart,
            math.min(chunkStart + chunkFrames, coarseFrames.length),
          ),
          referencePixels: coarseFrames.first.pixels,
          startShiftX: previous?.alignedFrames.last.shiftX ?? 0,
          startShiftY: previous?.alignedFrames.last.shiftY ?? 0,
        ),
      ),
    );
  }
  return CoarseAnalysisInput(
    alignedFrames: <AlignedFrame>[
      for (final CoarseChunkResult chunk in chunkResults)
        ...chunk.alignedFrames,
    ],
    shapesByWindow: [
      for (final CoarseChunkResult chunk in chunkResults)
        ...chunk.shapesByWindow,
    ],
    settings: empty.settings,
    totalFrameCount: empty.totalFrameCount,
  );
}
