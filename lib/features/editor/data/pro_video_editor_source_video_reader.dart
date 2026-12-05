import 'dart:io';

import 'package:pro_video_editor/pro_video_editor.dart';

import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/library/application/shot_video_info_reader.dart';
import 'package:ballpen_shot/features/library/domain/shot_video_info.dart';

/// 영상 정보 읽기 단일 원본: pro_video_editor 메타데이터(길이·해상도·프레임률·찍은 시각) + 파일 크기
/// 샷 저장·정보 보기(보관함), 편집기 프레임률, 영상 저장 시트가 같이 씀
class ProVideoEditorSourceVideoReader
    implements ExportSourceVideoReader, ShotVideoInfoReader {
  const ProVideoEditorSourceVideoReader();

  @override
  Future<ShotVideoInfo> readVideoInfo(String videoPath) async {
    final VideoMetadata metadata = await ProVideoEditor.instance.getMetadata(
      EditorVideo.file(videoPath),
    );
    final double? frameRate = metadata.frameRate;
    return ShotVideoInfo(
      duration: metadata.duration,
      widthPixels: metadata.resolution.width.round(),
      heightPixels: metadata.resolution.height.round(),
      framesPerSecond: frameRate != null && frameRate > 0 ? frameRate : 0,
      fileBytes: await File(videoPath).length(),
      recordedAt: metadata.date,
    );
  }

  /// 내보내기용 값 (짧은 변으로 예상 크기 계산)
  @override
  Future<ExportSourceVideoInfo> read(String videoPath) async {
    final ShotVideoInfo videoInfo = await readVideoInfo(videoPath);
    return ExportSourceVideoInfo(
      duration: videoInfo.duration,
      shortSidePixels: videoInfo.shortSidePixels,
      fileBytes: videoInfo.fileBytes,
      framesPerSecond: videoInfo.framesPerSecond,
    );
  }
}
