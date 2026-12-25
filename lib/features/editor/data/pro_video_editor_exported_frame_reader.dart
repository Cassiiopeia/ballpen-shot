import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pro_video_editor/pro_video_editor.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';

/// 저장 완료 카드 장면: 그 시각의 프레임 그대로 (키프레임 근처로 건너뛰면 선이 덜 그려진 화면이 나옴)
class ProVideoEditorExportedFrameReader implements ExportedVideoFrameReader {
  const ProVideoEditorExportedFrameReader();

  // 카드 긴 변 3배 밀도까지 (비율 유지)
  static const ui.Size _outputSize = ui.Size(720, 720);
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
