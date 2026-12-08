import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pro_video_editor/pro_video_editor.dart';

import 'package:ballpen_shot/features/editor/application/film_thumbnails.dart';

/// 필름 썸네일: pro_video_editor 프레임 읽기 (세로 영상 기준 작은 JPEG, 칸에서 가운데 자름)
/// 플러그인은 못 읽은 프레임을 빼고 돌려줘 칸이 밀리므로, 개수가 다르면 절반씩 나눠 다시 읽음 (한 장도 못 읽으면 빈 칸)
class ProVideoEditorFilmThumbnailReader implements FilmThumbnailReader {
  const ProVideoEditorFilmThumbnailReader();

  // 썸네일 크기 (칸 24x30 논리 픽셀의 3배 근처, 비율 유지), JPEG 품질
  static const ui.Size _outputSize = ui.Size(96, 128);
  static const int _jpegQuality = 60;

  @override
  Future<List<Uint8List>> read(String videoPath, List<Duration> times) =>
      _readExact(EditorVideo.file(videoPath), times);

  Future<List<Uint8List>> _readExact(
    EditorVideo video,
    List<Duration> times,
  ) async {
    final List<Uint8List> thumbnails = await ProVideoEditor.instance
        .getThumbnails(
          ThumbnailConfigs(
            video: video,
            outputSize: _outputSize,
            outputFormat: ThumbnailFormat.jpeg,
            jpegQuality: _jpegQuality,
            boxFit: ThumbnailBoxFit.cover,
            timestamps: times,
          ),
        );
    if (thumbnails.length == times.length) return thumbnails;
    if (times.length <= 1) {
      throw StateError('film thumbnail read failed at ${times.first}');
    }
    final int halfCount = times.length ~/ 2;
    return <Uint8List>[
      ...await _readExact(video, times.sublist(0, halfCount)),
      ...await _readExact(video, times.sublist(halfCount)),
    ];
  }
}
