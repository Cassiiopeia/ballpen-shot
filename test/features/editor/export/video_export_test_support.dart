import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/editor/application/video_export_request.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 0.5초 구간에 점 3개를 찍은 타구 (시작 시각만 바꿔 여러 개 만듦)
BallFlight createTestFlight({Duration startTime = const Duration(seconds: 1)}) {
  return BallFlight(
    points: <TrajectoryPoint>[
      TrajectoryPoint(time: startTime, position: const Offset(0.2, 0.8)),
      TrajectoryPoint(
        time: startTime + const Duration(milliseconds: 250),
        position: const Offset(0.5, 0.3),
      ),
      TrajectoryPoint(
        time: startTime + const Duration(milliseconds: 500),
        position: const Offset(0.8, 0.7),
      ),
    ],
  );
}

VideoExportRequest createTestExportRequest({
  List<BallFlight>? flights,
  bool isMirrored = false,
  String sourceVideoPath = '/videos/swing.mp4',
  VideoExportOptions options = const VideoExportOptions(),
  TrajectoryStyle style = TrajectoryStyle.fallback,
}) {
  return VideoExportRequest(
    sourceVideoPath: sourceVideoPath,
    videoDuration: const Duration(seconds: 4),
    videoAspectRatio: 9 / 16,
    videoFramesPerSecond: 30,
    flights: flights ?? <BallFlight>[createTestFlight()],
    style: style,
    options: options,
    isMirrored: isMirrored,
  );
}

/// 그림 파일을 작은 더미 파일로 대신 만드는 가짜 겹침 그림 만들기
class FakeOverlayFrameRasterizer implements OverlayFrameRasterizer {
  final List<Duration> sampleTimes = <Duration>[];

  /// 장을 만들기 직전 호출 (인자: 지금까지 만든 장 수, 취소 시험용)
  void Function(int createdFrameCount)? onBeforeRasterize;

  @override
  Future<void> rasterizeToFile({
    required Duration sampleTime,
    required int widthPixels,
    required int heightPixels,
    required bool isMirrored,
    required String filePath,
  }) async {
    onBeforeRasterize?.call(sampleTimes.length);
    sampleTimes.add(sampleTime);
    await File(filePath).writeAsBytes(const <int>[1, 2, 3]);
  }
}

/// 합성 결과를 더미 mp4로 대신하는 가짜 합성기: 실패·취소·진행률을 시험에서 정함
class FakeVideoExportEngine implements VideoExportEngine {
  Object? errorToThrow;
  List<double> progressesToReport = const <double>[0.5, 1];
  // true면 cancel()이 불릴 때까지 합성이 끝나지 않음
  bool shouldWaitForCancel = false;
  int cancelCallCount = 0;
  List<OverlayFrameFile>? renderedFrames;
  bool? renderedIsMirrored;
  int? renderedTargetShortSide;
  double? renderedSpeedFactor;
  Duration? renderedLastFrameHold;
  VoidCallback? onRenderStarted;

  final Completer<void> _cancelSignal = Completer<void>();

  @override
  Future<void> render({
    required String sourceVideoPath,
    required String outputVideoPath,
    required List<OverlayFrameFile> overlayFrames,
    required bool isMirrored,
    required int? targetShortSidePixels,
    required double playbackSpeedFactor,
    required Duration lastFrameHoldDuration,
    required Duration sourceDuration,
    required ValueChanged<double> onProgress,
  }) async {
    renderedLastFrameHold = lastFrameHoldDuration;
    renderedTargetShortSide = targetShortSidePixels;
    renderedSpeedFactor = playbackSpeedFactor;
    renderedFrames = overlayFrames;
    renderedIsMirrored = isMirrored;
    onRenderStarted?.call();
    if (shouldWaitForCancel) {
      await _cancelSignal.future;
      throw const VideoExportCancelledException();
    }
    final Object? error = errorToThrow;
    if (error != null) throw error;
    progressesToReport.forEach(onProgress);
    await File(outputVideoPath).writeAsBytes(const <int>[0]);
  }

  @override
  Future<void> cancel() async {
    cancelCallCount++;
    if (!_cancelSignal.isCompleted) _cancelSignal.complete();
  }
}

/// 호출 기록만 남기는 가짜 전달 (실패를 시험에서 정함)
class FakeExportedVideoDelivery implements ExportedVideoDelivery {
  Object? errorToThrow;
  final List<String> galleryPaths = <String>[];
  final List<String> sharedPaths = <String>[];

  @override
  Future<void> saveToGallery(String videoPath) async {
    final Object? error = errorToThrow;
    if (error != null) throw error;
    galleryPaths.add(videoPath);
  }

  @override
  Future<void> share(String videoPath) async {
    final Object? error = errorToThrow;
    if (error != null) throw error;
    sharedPaths.add(videoPath);
  }
}
