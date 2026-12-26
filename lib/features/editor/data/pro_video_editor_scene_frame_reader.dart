import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pro_video_editor/pro_video_editor.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';

/// 저장 화면 장면: 원본 영상의 그 시각 프레임 그대로 (키프레임 근처로 건너뛰면 선과 장면이 어긋남)
class ProVideoEditorSceneFrameReader implements VideoSceneFrameReader {
  const ProVideoEditorSceneFrameReader();

  // 장면 긴 변 상한 (비율 유지)
  static const ui.Size _outputSize = ui.Size(1280, 1280);
  static const int _jpegQuality = 85;

  @override
  Future<Uint8List?> readFrame(String videoPath, Duration time) async {
    try {
      final List<Uint8List> frames = await ProVideoEditor.instance
          .getThumbnails(
            ThumbnailConfigs(
              video: EditorVideo.file(videoPath),
              outputSize: _outputSize,
              outputFormat: ThumbnailFormat.jpeg,
              jpegQuality: _jpegQuality,
              boxFit: ThumbnailBoxFit.contain,
              timestamps: <Duration>[time],
            ),
          );
      return frames.firstOrNull;
    } catch (error) {
      AppLogger.error('export scene', 'frame read failed', error: error);
      return null;
    }
  }
}
