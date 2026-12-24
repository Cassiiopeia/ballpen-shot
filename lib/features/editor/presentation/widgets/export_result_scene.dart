import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/library/application/export_card_thumbnail.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/export_save_scene.dart';

/// 저장 시트의 장면: 내보내기 상태 > 장면 값, 완료하면 저장한 영상의 한 장면을 뽑아 카드로
class ExportResultScene extends StatefulWidget {
  const ExportResultScene({
    super.key,
    required this.state,
    required this.lineColor,
    required this.readSavedDuration,
    this.thumbnail = const ExportCardThumbnail(),
  });

  final VideoExportState state;
  final Color lineColor;
  final Duration Function() readSavedDuration;
  final ExportCardThumbnail thumbnail;

  @override
  State<ExportResultScene> createState() => _ExportResultSceneState();
}

class _ExportResultSceneState extends State<ExportResultScene> {
  // 카드 장면 시각: 선이 거의 다 그려진 뒤 (저장 길이 대비)
  static const double _frameRatio = 0.75;

  String? _thumbnailFilePath;
  String? _requestedVideoPath;

  @override
  void initState() {
    super.initState();
    unawaited(_extractThumbnail());
  }

  @override
  void didUpdateWidget(ExportResultScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    unawaited(_extractThumbnail());
  }

  @override
  void dispose() {
    final String? thumbnailFilePath = _thumbnailFilePath;
    if (thumbnailFilePath != null) {
      unawaited(widget.thumbnail.delete(thumbnailFilePath));
    }
    super.dispose();
  }

  /// 완료한 영상마다 한 번: 장면 추출 > 카드 표시 (실패하면 카드 없이 착지 장면만)
  Future<void> _extractThumbnail() async {
    final String? videoPath = widget.state.outputVideoPath;
    if (widget.state.status != VideoExportStatus.completed ||
        videoPath == null ||
        videoPath == _requestedVideoPath) {
      return;
    }
    _requestedVideoPath = videoPath;
    final String? thumbnailPath = await widget.thumbnail.extract(
      videoPath,
      widget.readSavedDuration() * _frameRatio,
    );
    if (thumbnailPath == null) return;
    if (!mounted) return widget.thumbnail.delete(thumbnailPath);
    setState(() => _thumbnailFilePath = thumbnailPath);
  }

  @override
  Widget build(BuildContext context) {
    final VideoExportState state = widget.state;
    final bool isCompleted = state.status == VideoExportStatus.completed;
    return ExportSaveScene(
      progress: state.isRunning ? state.progress : 0,
      lineColor: widget.lineColor,
      isCompleted: isCompleted,
      isFlightShown: state.isRunning || isCompleted,
      thumbnailFilePath: isCompleted ? _thumbnailFilePath : null,
    );
  }
}
