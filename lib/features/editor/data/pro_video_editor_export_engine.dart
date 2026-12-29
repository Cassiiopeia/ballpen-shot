import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pro_video_editor/pro_video_editor.dart';

import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/editor/data/hlg_sdr_source_converter.dart';
import 'package:ballpen_shot/features/library/domain/output_timeline.dart';

/// pro_video_editor로 영상 합성: 겹침 그림 PNG를 구간마다 ImageLayer로 올려 mp4 저장
/// Android 의 HLG 원본은 SDR 사본을 먼저 만들어 합성 (편집 화면과 같은 밝기, #531)
/// 좌우 반전은 영상에만 적용되고 겹침 그림에는 적용되지 않아(Android 처리 순서) 그림을 미리 뒤집어 받음
class ProVideoEditorExportEngine implements VideoExportEngine {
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
    required bool isSoundMuted,
    required Rect? frameArea,
    required int? targetShortSidePixels,
    required Duration videoDuration,
    required List<SpeedSegment> segments,
    required ValueChanged<double> onProgress,
  }) async {
    _isCancelRequested = false;
    final String sdrSourcePath = '$outputVideoPath$_sdrSourceSuffix';
    final EditorVideo sourceVideo = EditorVideo.file(
      await _prepareSource(sourceVideoPath, sdrSourcePath),
    );
    final (Rect? cropPixels, double resolutionScale) = await _readOutputSize(
      sourceVideo,
      frameArea: frameArea,
      isMirrored: isMirrored,
      targetShortSidePixels: targetShortSidePixels,
    );
    final VideoRenderData renderData = VideoRenderData(
      enableAudio: !isSoundMuted,
      videoSegments: _buildVideoSegments(
        sourceVideo: sourceVideo,
        videoDuration: videoDuration,
        segments: segments,
      ),
      imageLayers: <ImageLayer>[
        for (final OverlayFrameFile frame in overlayFrames)
          ImageLayer(
            image: EditorLayerImage.file(frame.filePath),
            startTime: frame.startTime,
            endTime: frame.endTime,
          ),
      ],
      // 자를 때는 겹침 그림(원본 크기)도 영상과 같이 잘림
      imageBytesWithCropping:
          cropPixels != null ||
          shouldFlipBeforeOverlay(
            isMirrored: isMirrored,
            platform: defaultTargetPlatform,
          ),
      transform: isMirrored || cropPixels != null || resolutionScale != 1
          ? ExportTransform(
              flipX: isMirrored,
              x: cropPixels?.left.round(),
              y: cropPixels?.top.round(),
              width: cropPixels?.width.round(),
              height: cropPixels?.height.round(),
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

  /// 원본 구간마다 자른 범위와 배속 적용 (영상 끝 뒤에 붙이는 구간 없음, #1050)
  List<VideoSegment> _buildVideoSegments({
    required EditorVideo sourceVideo,
    required Duration videoDuration,
    required List<SpeedSegment> segments,
  }) {
    return <VideoSegment>[
      for (final SpeedSegment segment in segments)
        VideoSegment(
          video: sourceVideo,
          // 구간 밖은 디코드·인코딩하지 않음 (겹침 층 시각은 첫 구간 시작이 0인 출력 시간)
          startTime: segment.start > Duration.zero ? segment.start : null,
          endTime: segment.end < videoDuration ? segment.end : null,
          playbackSpeed: segment.speed == 1 ? null : segment.speed,
        ),
    ];
  }

  /// 영상 크기 > (자를 픽셀 영역, 축소 배율): 배율은 남는 화면의 짧은 변이 목표를 넘을 때만 1 미만
  Future<(Rect?, double)> _readOutputSize(
    EditorVideo sourceVideo, {
    required Rect? frameArea,
    required bool isMirrored,
    required int? targetShortSidePixels,
  }) async {
    if (frameArea == null && targetShortSidePixels == null) return (null, 1.0);
    final Size videoSize = (await ProVideoEditor.instance.getMetadata(
      sourceVideo,
    )).resolution;
    final Rect? cropPixels = frameArea == null
        ? null
        : toCropPixels(
            frameArea,
            videoSize: videoSize,
            isMirrored: isMirrored,
            platform: defaultTargetPlatform,
          );
    final double shortSide = (cropPixels?.size ?? videoSize).shortestSide;
    final double scale =
        targetShortSidePixels == null || shortSide <= targetShortSidePixels
        ? 1
        : targetShortSidePixels / shortSide;
    return (cropPixels, scale);
  }

  /// 보이는 방향 0..1 영역 > 짝수 픽셀 사각 (인코더 조건)
  /// Android 합성기는 좌우 반전일 때 x 를 한 번 더 뒤집어, 미리 뒤집어 넘김
  @visibleForTesting
  static Rect toCropPixels(
    Rect area, {
    required Size videoSize,
    required bool isMirrored,
    required TargetPlatform platform,
  }) {
    int toEven(double value) => (value / 2).floor() * 2;
    final int width = toEven(area.width * videoSize.width);
    final int height = toEven(area.height * videoSize.height);
    final int left = toEven(area.left * videoSize.width);
    final int top = toEven(area.top * videoSize.height);
    final bool isMirrorUndoneByEngine =
        isMirrored && platform == TargetPlatform.android;
    return Rect.fromLTWH(
      (isMirrorUndoneByEngine ? videoSize.width.round() - left - width : left)
          .toDouble(),
      top.toDouble(),
      width.toDouble(),
      height.toDouble(),
    );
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
