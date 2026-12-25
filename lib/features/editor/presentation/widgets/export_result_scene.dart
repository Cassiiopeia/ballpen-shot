import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/export_save_scene.dart';

/// 저장 시트의 장면: 내보내기 상태 > 장면 값, 영상이 만들어지면 한 장면을 뽑아 완료 카드로
class ExportResultScene extends ConsumerStatefulWidget {
  const ExportResultScene({
    super.key,
    required this.state,
    required this.lineColor,
    required this.readCardFrameTime,
  });

  final VideoExportState state;
  final Color lineColor;
  final Duration Function() readCardFrameTime;

  @override
  ConsumerState<ExportResultScene> createState() => _ExportResultSceneState();
}

class _ExportResultSceneState extends ConsumerState<ExportResultScene> {
  ExportSavedFrame? _savedFrame;
  String? _requestedVideoPath;

  @override
  void initState() {
    super.initState();
    unawaited(_readSavedFrame());
  }

  @override
  void didUpdateWidget(ExportResultScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    unawaited(_readSavedFrame());
  }

  /// 만든 영상마다 한 번: 장면 읽기 > 비율 확인 > 카드 (담는 중에 미리 읽어 완료와 함께 솟음, 실패하면 착지 장면만)
  Future<void> _readSavedFrame() async {
    final String? videoPath = widget.state.outputVideoPath;
    if (videoPath == null || videoPath == _requestedVideoPath) return;
    _requestedVideoPath = videoPath;
    final Uint8List? imageBytes = await ref
        .read(exportedVideoFrameReaderProvider)
        .readFrame(videoPath, widget.readCardFrameTime());
    if (imageBytes == null || !mounted) return;
    final ui.Image image = await decodeImageFromList(imageBytes);
    final double aspectRatio = image.width / image.height;
    image.dispose();
    if (!mounted) return;
    setState(
      () => _savedFrame = (imageBytes: imageBytes, aspectRatio: aspectRatio),
    );
  }

  @override
  Widget build(BuildContext context) {
    final VideoExportState state = widget.state;
    final bool isFinished =
        state.status == VideoExportStatus.completed && !state.isBusy;
    return ExportSaveScene(
      progress: state.isBusy ? state.progress : 0,
      lineColor: widget.lineColor,
      isCompleted: isFinished,
      isFlightShown: state.isBusy || isFinished,
      savedFrame: isFinished ? _savedFrame : null,
    );
  }
}
