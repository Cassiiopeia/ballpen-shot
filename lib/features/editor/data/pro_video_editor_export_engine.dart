import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pro_video_editor/pro_video_editor.dart';

import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/editor/data/hlg_sdr_source_converter.dart';

/// pro_video_editor로 영상 합성: 겹침 그림 PNG를 구간마다 ImageLayer로 올려 mp4 저장
/// Android 의 HLG 원본은 SDR 사본을 먼저 만들어 합성 (편집 화면과 같은 밝기, #531)
/// 영상 끝을 넘는 궤적은 마지막 프레임 근처를 아주 느리게 늘린 구간을 끝에 붙여 멈춘 화면처럼 보이게 함 (소리 없음, #84)
/// 좌우 반전은 영상에만 적용되고 겹침 그림에는 적용되지 않아(Android 처리 순서) 그림을 미리 뒤집어 받음
class ProVideoEditorExportEngine implements VideoExportEngine {
  // 멈춘 화면으로 늘릴 원본 끝부분 길이 (프레임 하나쯤)
  static const Duration freezeSourceSpan = Duration(milliseconds: 40);

  // HLG 사본 파일 이름 뒤 글 (결과 파일 옆, 합성 뒤 삭제)
  static const String _sdrSourceSuffix = '.source-sdr.mp4';

  final HlgSdrSourceConverter _colorConverter = HlgSdrSourceConverter();

  String? _runningTaskId;

  // 작업 ID 가 생기기 전(색 변환, 해상도 읽기) 눌린 취소
  bool _isCancelRequested = false;

  /// 뒤집기를 겹침·축소보다 먼저 영상에만 적용할지 (iOS·macOS)
  /// 플러그인 Apple 합성기의 기본 순서는 축소 전 중심으로 뒤집어, 축소 저장에서 화면이 (원본 폭 - 출력 폭)만큼 밀림 (#484)
  /// Android 합성기는 뒤집기가 겹침·축소보다 먼저라 그대로
  @visibleForTesting
  static bool shouldFlipBeforeOverlay({
    required bool isMirrored,
    required TargetPlatform platform,
  }) =>
      isMirrored &&
      (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS);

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
    required Duration? trimStart,
    required Duration? trimEnd,
    required ValueChanged<double> onProgress,
  }) async {
    _isCancelRequested = false;
    final String sdrSourcePath = '$outputVideoPath$_sdrSourceSuffix';
    final EditorVideo sourceVideo = EditorVideo.file(
      await _prepareSource(sourceVideoPath, sdrSourcePath),
    );
    final double resolutionScale = await _readResolutionScale(
      sourceVideo,
      targetShortSidePixels,
    );
    final VideoRenderData renderData = VideoRenderData(
      videoSegments: _buildVideoSegments(
        sourceVideo: sourceVideo,
        playbackSpeedFactor: playbackSpeedFactor,
        lastFrameHoldDuration: lastFrameHoldDuration,
        sourceDuration: sourceDuration,
        trimStart: trimStart,
        trimEnd: trimEnd,
      ),
      imageLayers: <ImageLayer>[
        for (final OverlayFrameFile frame in overlayFrames)
          ImageLayer(
            image: EditorLayerImage.file(frame.filePath),
            startTime: frame.startTime,
            endTime: frame.endTime,
          ),
      ],
      imageBytesWithCropping: shouldFlipBeforeOverlay(
        isMirrored: isMirrored,
        platform: defaultTargetPlatform,
      ),
      transform: isMirrored || resolutionScale != 1
          ? ExportTransform(
              flipX: isMirrored,
              scaleX: resolutionScale == 1 ? null : resolutionScale,
              scaleY: resolutionScale == 1 ? null : resolutionScale,
            )
          : null,
    );
    try {
      await _renderToFile(outputVideoPath, renderData, onProgress);
    } finally {
      final File sdrSource = File(sdrSourcePath);
      if (sdrSource.existsSync()) sdrSource.deleteSync();
    }
  }

  /// 합성에 쓸 영상 경로 (HLG 는 SDR 사본, 변환 중 취소면 취소 예외)
  Future<String> _prepareSource(String sourcePath, String sdrPath) async {
    try {
      return await _colorConverter.prepare(
        sourcePath: sourcePath,
        outputPath: sdrPath,
      );
    } on PlatformException {
      throw const VideoExportCancelledException();
    }
  }

  /// 본 구간 + 멈춘 화면 구간 (유지 시간이 있을 때만)
  List<VideoSegment> _buildVideoSegments({
    required EditorVideo sourceVideo,
    required double playbackSpeedFactor,
    required Duration lastFrameHoldDuration,
    required Duration sourceDuration,
    required Duration? trimStart,
    required Duration? trimEnd,
  }) {
    return <VideoSegment>[
      VideoSegment(
        video: sourceVideo,
        // 구간 밖은 디코드·인코딩하지 않음 (겹침 층 시각은 구간 시작이 0인 출력 시간)
        startTime: trimStart != null && trimStart > Duration.zero
            ? trimStart
            : null,
        endTime: trimEnd,
        playbackSpeed: playbackSpeedFactor == 1 ? null : playbackSpeedFactor,
      ),
      if (lastFrameHoldDuration > Duration.zero &&
          sourceDuration > freezeSourceSpan)
        VideoSegment(
          video: sourceVideo,
          startTime: sourceDuration - freezeSourceSpan,
          endTime: sourceDuration,
          // 원본 끝부분을 유지 시간만큼 늘림 (Android 는 첫 프레임 반복, 소리 길이는 배속으로)
          playbackSpeed:
              freezeSourceSpan.inMicroseconds /
              lastFrameHoldDuration.inMicroseconds,
          volume: 0,
          holdsFirstFrame: true,
        ),
    ];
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
  Future<void> join({
    required List<String> videoPaths,
    required String outputVideoPath,
    required ValueChanged<double> onProgress,
  }) {
    _isCancelRequested = false;
    return _renderToFile(
      outputVideoPath,
      VideoRenderData(
        videoSegments: <VideoSegment>[
          for (final String videoPath in videoPaths)
            VideoSegment(video: EditorVideo.file(videoPath)),
        ],
      ),
      onProgress,
    );
  }

  /// 합성 1회: 취소 확인 > 작업 ID 보관 > 진행률 전달 > 파일 쓰기
  Future<void> _renderToFile(
    String outputVideoPath,
    VideoRenderData renderData,
    ValueChanged<double> onProgress,
  ) async {
    if (_isCancelRequested) throw const VideoExportCancelledException();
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

  @override
  Future<void> cancel() async {
    _isCancelRequested = true;
    await _colorConverter.cancel();
    final String? taskId = _runningTaskId;
    if (taskId != null) await ProVideoEditor.instance.cancel(taskId);
  }
}
