import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:pro_video_editor/pro_video_editor.dart';

import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';

/// pro_video_editor로 영상 합성: 겹침 그림 PNG를 구간마다 ImageLayer로 올려 mp4 저장
/// 좌우 반전은 영상에만 적용되고 겹침 그림에는 적용되지 않아(Android 처리 순서) 그림을 미리 뒤집어 받음
class ProVideoEditorExportEngine implements VideoExportEngine {
  String? _runningTaskId;

  @override
  Future<void> render({
    required String sourceVideoPath,
    required String outputVideoPath,
    required List<OverlayFrameFile> overlayFrames,
    required bool isMirrored,
    required int? targetShortSidePixels,
    required double playbackSpeedFactor,
    required ValueChanged<double> onProgress,
  }) async {
    final EditorVideo sourceVideo = EditorVideo.file(sourceVideoPath);
    final double resolutionScale = await _readResolutionScale(
      sourceVideo,
      targetShortSidePixels,
    );
    final VideoRenderData renderData = VideoRenderData(
      videoSegments: <VideoSegment>[
        VideoSegment(
          video: sourceVideo,
          playbackSpeed: playbackSpeedFactor == 1 ? null : playbackSpeedFactor,
        ),
      ],
      imageLayers: <ImageLayer>[
        for (final OverlayFrameFile frame in overlayFrames)
          ImageLayer(
            image: EditorLayerImage.file(frame.filePath),
            startTime: frame.startTime,
            endTime: frame.endTime,
          ),
      ],
      transform: isMirrored || resolutionScale != 1
          ? ExportTransform(
              flipX: isMirrored,
              scaleX: resolutionScale == 1 ? null : resolutionScale,
              scaleY: resolutionScale == 1 ? null : resolutionScale,
            )
          : null,
    );
    _runningTaskId = renderData.id;
    final StreamSubscription<ProgressModel> progressSubscription = renderData
        .progressStream
        .listen((ProgressModel progress) => onProgress(progress.progress));
    try {
      await ProVideoEditor.instance.renderVideoToFile(
        outputVideoPath,
        renderData,
      );
    } on RenderCanceledException {
      throw const VideoExportCancelledException();
    } finally {
      _runningTaskId = null;
      await progressSubscription.cancel();
    }
  }

  /// 목표 짧은 변 > 축소 배율 (원본이 목표 이하이거나 원본 크기를 읽지 못하면 1)
  Future<double> _readResolutionScale(
    EditorVideo sourceVideo,
    int? targetShortSidePixels,
  ) async {
    if (targetShortSidePixels == null) return 1;
    final VideoMetadata metadata = await ProVideoEditor.instance.getMetadata(
      sourceVideo,
    );
    final double sourceShortSide = metadata.resolution.shortestSide;
    return sourceShortSide <= targetShortSidePixels
        ? 1
        : targetShortSidePixels / sourceShortSide;
  }

  @override
  Future<void> cancel() async {
    final String? taskId = _runningTaskId;
    if (taskId != null) await ProVideoEditor.instance.cancel(taskId);
  }
}
