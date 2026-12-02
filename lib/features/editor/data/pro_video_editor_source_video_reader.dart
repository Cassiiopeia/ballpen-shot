import 'dart:io';

import 'package:pro_video_editor/pro_video_editor.dart';

import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';

/// 원본 영상 정보 읽기: pro_video_editor 메타데이터(길이·해상도·프레임률) + 파일 크기
class ProVideoEditorSourceVideoReader implements ExportSourceVideoReader {
  const ProVideoEditorSourceVideoReader();

  @override
  Future<ExportSourceVideoInfo> read(String videoPath) async {
    final VideoMetadata metadata = await ProVideoEditor.instance.getMetadata(
      EditorVideo.file(videoPath),
    );
    final double? frameRate = metadata.frameRate;
    return ExportSourceVideoInfo(
      duration: metadata.duration,
      shortSidePixels: metadata.resolution.shortestSide.round(),
      fileBytes: await File(videoPath).length(),
      framesPerSecond: frameRate != null && frameRate > 0 ? frameRate : 0,
    );
  }
}
