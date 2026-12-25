import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/video/export_directory_name.dart';
import 'package:ballpen_shot/features/editor/application/export_file_namer.dart';
import 'package:ballpen_shot/features/editor/application/video_export_plan.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/editor/application/video_export_request.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_window.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_number_window.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_scorecard_window.dart';

/// 영상 내보내기: 계획 > 겹침 그림 파일 만들기 > 영상 합성 > 임시 그림 정리
/// 진행률은 겹침 그림 만들기가 앞 20%, 합성이 나머지 80%
class VideoExportService {
  VideoExportService({
    required VideoExportEngine engine,
    required Future<Directory> Function() resolveWorkDirectory,
    required Duration fadeOutDuration,
  }) : _engine = engine,
       _resolveWorkDirectory = resolveWorkDirectory,
       _fadeOutDuration = fadeOutDuration;

  // 겹침 그림 긴 변 최대 픽셀 (영상에 꽉 채워 늘어나므로 해상도보다 장수·용량이 중요)
  static const int overlayLongSidePixels = 1280;
  // 진행률 중 겹침 그림 만들기가 차지하는 비율
  static const double rasterizeProgressShare = 0.2;
  // 이어 붙이기 전 타구별 중간 영상 (밖으로 나가지 않아 이름을 쓰지 않음)
  static const String _joinPartFileName = 'join_part.mp4';
  // 카드 장면: 착지 뒤 (지우기 전 유지 시간 안), 영상 끝에서 띄움, 선 없을 때의 위치
  static const Duration _cardFrameDelayAfterLanding = Duration(
    milliseconds: 300,
  );
  static const Duration _cardFrameEndMargin = Duration(milliseconds: 100);
  static const double _cardFrameRatioWithoutLine = 0.75;

  // 저장·공유 파일 이름을 만드는 한 곳
  final ExportFileNamer _fileNamer = ExportFileNamer();
  final VideoExportEngine _engine;
  final Future<Directory> Function() _resolveWorkDirectory;
  final Duration _fadeOutDuration;

  /// 요청 > 계획 (그릴 궤적도 스코어 표시도 없으면 빈 계획, 자른 구간 밖은 제외)
  VideoExportPlan buildPlan(VideoExportRequest request) =>
      VideoExportPlan.build(
        flights: request.flights,
        style: request.style,
        isFullPathVisible: request.options.isFullPathVisible,
        videoDuration: request.videoDuration,
        videoFramesPerSecond: request.videoFramesPerSecond,
        fadeOutDuration: _fadeOutDuration,
        playbackSpeedFactor: request.options.playbackSpeed.factor,
        markerWindows: request.overlay.markers.hasVisibleMarker
            ? ShotMarkerWindow.windowsOf(request.flights)
            : const <ShotMarkerWindow>[],
        numberWindows: ShotNumberWindow.windowsOf(
          request.flights,
          request.overlay.numbers,
          isCountingEnabled: request.isOverlayMotionEnabled,
        ),
        scorecardWindow: ShotScorecardWindow.of(
          request.overlay.scorecard,
          isFadeEnabled: request.isOverlayMotionEnabled,
        ),
        trim: request.trim,
      );

  /// 요청 > 저장될 영상 길이: (남기는 원본 구간 / 배속) + 마지막 화면을 멈춰 두는 시간
  Duration toSavedDuration(VideoExportRequest request) {
    final Duration kept = request.trim?.duration ?? request.videoDuration;
    final Duration played = Duration(
      microseconds: (kept.inMicroseconds / request.options.playbackSpeed.factor)
          .round(),
    );
    return request.options.isTrajectoryIncluded
        ? played + buildPlan(request).lastFrameHoldDuration
        : played;
  }

  /// 완료 카드의 장면 시각 (저장 영상 기준): 마지막 착지 직후라 선이 다 그려진 화면, 선이 없으면 저장 길이의 75%
  Duration toCardFrameTime(VideoExportRequest request) {
    final Duration savedDuration = toSavedDuration(request);
    final Duration trimStart = request.trim?.start ?? Duration.zero;
    final Duration trimEnd = request.trim?.end ?? request.videoDuration;
    // 자른 구간 안에서 착지하는 타구 (구간 끝에서 잘리는 타구만 있으면 그려진 데까지)
    final Iterable<Duration> landingTimes = <Duration>[
      for (final BallFlight flight in request.flights)
        if (flight.points.isNotEmpty &&
            flight.points.first.time < trimEnd &&
            flight.points.last.time > trimStart)
          flight.points.last.time,
    ];
    if (!request.options.isTrajectoryIncluded || landingTimes.isEmpty) {
      return savedDuration * _cardFrameRatioWithoutLine;
    }
    final Duration lastLanding = landingTimes.reduce(
      (Duration latest, Duration time) => time > latest ? time : latest,
    );
    final Duration shownTime =
        (lastLanding + _cardFrameDelayAfterLanding - trimStart) *
        (1 / request.options.playbackSpeed.factor);
    final Duration lastFrameTime = savedDuration - _cardFrameEndMargin;
    final Duration frameTime = shownTime < lastFrameTime
        ? shownTime
        : lastFrameTime;
    return frameTime.isNegative ? Duration.zero : frameTime;
  }

  /// 이어 붙인 영상의 장면 시각: 앞 타구들의 길이 + 마지막 타구의 장면 시각
  Duration toJoinedCardFrameTime(List<VideoExportRequest> requests) =>
      requests
          .take(requests.length - 1)
          .fold(
            Duration.zero,
            (Duration total, VideoExportRequest request) =>
                total + toSavedDuration(request),
          ) +
      toCardFrameTime(requests.last);

  /// 내보낼 것이 있는지: 궤적 없는 저장, 자른 구간, 또는 그릴 선·스코어 표시
  bool hasSomethingToSave(VideoExportRequest request) =>
      !request.options.isTrajectoryIncluded ||
      request.trim != null ||
      !buildPlan(request).isEmpty;

  /// 영상 내보내기: 완료한 영상 경로 반환, 취소되면 VideoExportCancelledException
  Future<String> export({
    required VideoExportRequest request,
    required OverlayFrameRasterizer rasterizer,
    required ValueChanged<double> onProgress,
    required ValueChanged<VideoExportStage> onStageChanged,
    required bool Function() isCancelRequested,
    bool isJoinPart = false,
  }) async {
    // 궤적 없는 원본 저장은 그림 없이 합성만
    final bool isTrajectoryIncluded = request.options.isTrajectoryIncluded;
    final VideoExportPlan plan = isTrajectoryIncluded
        ? buildPlan(request)
        : VideoExportPlan.empty;
    // 자른 구간 안에 그림이 하나도 없으면 영상만 내보냄 (잘리는 타구는 편집 화면이 알림)
    if (isTrajectoryIncluded && plan.isEmpty && request.trim == null) {
      throw StateError('no trajectory to export');
    }
    final double rasterizeShare = isTrajectoryIncluded
        ? rasterizeProgressShare
        : 0;
    final Directory exportDirectory = await _createExportDirectory();
    final Directory frameDirectory = Directory('${exportDirectory.path}/frames')
      ..createSync();
    final String outputVideoPath =
        '${exportDirectory.path}/${isJoinPart ? _joinPartFileName : _fileNamer.next()}';
    try {
      AppLogger.info(
        'video export start',
        '${plan.slots.length} overlay frames, trim=${request.trim?.start.inMilliseconds}~${request.trim?.end.inMilliseconds}ms, mirrored=${request.isMirrored}, options=${request.options.resolution.name}/${request.options.playbackSpeed.name}/trajectory=$isTrajectoryIncluded',
      );
      onStageChanged(VideoExportStage.preparingOverlay);
      final List<OverlayFrameFile> overlayFrames = await _rasterizeFrames(
        request: request,
        plan: plan,
        rasterizer: rasterizer,
        frameDirectory: frameDirectory,
        onProgress: onProgress,
        isCancelRequested: isCancelRequested,
      );
      if (isCancelRequested()) throw const VideoExportCancelledException();
      onStageChanged(VideoExportStage.encoding);
      await _engine.render(
        sourceVideoPath: request.sourceVideoPath,
        outputVideoPath: outputVideoPath,
        overlayFrames: overlayFrames,
        isMirrored: request.isMirrored,
        targetShortSidePixels: request.options.resolution.shortSidePixels,
        playbackSpeedFactor: request.options.playbackSpeed.factor,
        lastFrameHoldDuration: plan.lastFrameHoldDuration,
        sourceDuration: request.videoDuration,
        trimStart: request.trim?.start,
        trimEnd: _toTrimEnd(request),
        onProgress: (double renderProgress) => onProgress(
          rasterizeShare +
              (1 - rasterizeShare) * renderProgress.clamp(0.0, 1.0),
        ),
      );
      AppLogger.info('video export done', 'rendered output file');
      return outputVideoPath;
    } catch (_) {
      // 실패·취소 시 반쯤 만든 결과물까지 삭제 (사유 분류는 호출한 쪽)
      await _deleteIfExists(exportDirectory);
      rethrow;
    } finally {
      // (성공·실패 공통) 임시 겹침 그림 삭제
      await _deleteIfExists(frameDirectory);
    }
  }

  /// 타구마다 만든 영상 > 순서대로 이어 붙임 (진행률은 타구 수 + 이어 붙이기 1 로 나눔)
  Future<String> exportJoined({
    required List<(VideoExportRequest, OverlayFrameRasterizer)> clips,
    required ValueChanged<double> onProgress,
    required bool Function() isCancelRequested,
  }) async {
    final int stepCount = clips.length + 1;
    final List<String> clipPaths = <String>[];
    try {
      for (final (int index, (request, rasterizer)) in clips.indexed) {
        clipPaths.add(
          await export(
            request: request,
            rasterizer: rasterizer,
            onProgress: (double progress) =>
                onProgress((index + progress) / stepCount),
            onStageChanged: (_) {},
            isCancelRequested: isCancelRequested,
            isJoinPart: true,
          ),
        );
      }
      if (isCancelRequested()) throw const VideoExportCancelledException();
      return await _join(clipPaths, onProgress, stepCount);
    } finally {
      // (성공·실패 공통) 타구별 중간 영상 삭제
      for (final String clipPath in clipPaths) {
        await deleteExport(clipPath);
      }
    }
  }

  Future<String> _join(
    List<String> clipPaths,
    ValueChanged<double> onProgress,
    int stepCount,
  ) async {
    final Directory exportDirectory = await _createExportDirectory();
    final String outputVideoPath =
        '${exportDirectory.path}/${_fileNamer.next()}';
    try {
      await _engine.join(
        videoPaths: clipPaths,
        outputVideoPath: outputVideoPath,
        onProgress: (double progress) => onProgress(
          (clipPaths.length + progress.clamp(0.0, 1.0)) / stepCount,
        ),
      );
    } catch (_) {
      await _deleteIfExists(exportDirectory);
      rethrow;
    }
    AppLogger.info('video export joined', 'clips=${clipPaths.length}');
    return outputVideoPath;
  }

  /// 구간 끝이 영상 끝이면 null (끝을 자르지 않음)
  Duration? _toTrimEnd(VideoExportRequest request) {
    final Duration? trimEnd = request.trim?.end;
    return trimEnd != null && trimEnd < request.videoDuration ? trimEnd : null;
  }

  /// 내보낸 영상과 그 임시 폴더 삭제 (결과 시트를 닫을 때)
  Future<void> deleteExport(String outputVideoPath) =>
      _deleteIfExists(File(outputVideoPath).parent);

  /// 구간마다 겹침 그림 PNG 저장 (취소 확인 > 한 장 저장 > 진행률)
  Future<List<OverlayFrameFile>> _rasterizeFrames({
    required VideoExportRequest request,
    required VideoExportPlan plan,
    required OverlayFrameRasterizer rasterizer,
    required Directory frameDirectory,
    required ValueChanged<double> onProgress,
    required bool Function() isCancelRequested,
  }) async {
    final (int widthPixels, int heightPixels) = overlaySizePixels(
      request.videoAspectRatio,
    );
    final List<OverlayFrameFile> overlayFrames = <OverlayFrameFile>[];
    for (final (int frameIndex, OverlayFrameSlot slot) in plan.slots.indexed) {
      if (isCancelRequested()) throw const VideoExportCancelledException();
      final String filePath = '${frameDirectory.path}/frame_$frameIndex.png';
      await rasterizer.rasterizeToFile(
        sampleTime: slot.sampleTime,
        widthPixels: widthPixels,
        heightPixels: heightPixels,
        isMirrored: request.isMirrored,
        filePath: filePath,
      );
      overlayFrames.add(
        OverlayFrameFile(
          filePath: filePath,
          startTime: slot.startTime,
          endTime: slot.endTime,
        ),
      );
      onProgress(rasterizeProgressShare * (frameIndex + 1) / plan.slots.length);
    }
    return overlayFrames;
  }

  /// 영상 비율 > 겹침 그림 (가로, 세로) 픽셀: 긴 변을 overlayLongSidePixels에 맞춤
  @visibleForTesting
  static (int, int) overlaySizePixels(double videoAspectRatio) {
    final double safeAspectRatio = videoAspectRatio > 0 ? videoAspectRatio : 1;
    return safeAspectRatio >= 1
        ? (
            overlayLongSidePixels,
            math.max(1, (overlayLongSidePixels / safeAspectRatio).round()),
          )
        : (
            math.max(1, (overlayLongSidePixels * safeAspectRatio).round()),
            overlayLongSidePixels,
          );
  }

  Future<Directory> _createExportDirectory() async {
    final Directory workDirectory = await _resolveWorkDirectory();
    return Directory(
      '${workDirectory.path}/$exportDirectoryNamePrefix'
      '${DateTime.now().microsecondsSinceEpoch}',
    ).create(recursive: true);
  }

  Future<void> _deleteIfExists(FileSystemEntity entity) async {
    try {
      if (entity.existsSync()) await entity.delete(recursive: true);
    } on FileSystemException catch (error) {
      AppLogger.warning('video export cleanup', 'delete failed', error: error);
    }
  }
}
