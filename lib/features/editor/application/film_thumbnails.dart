import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/editor/data/pro_video_editor_film_thumbnail_reader.dart';

/// 필름 줄 썸네일 읽기 (영상 경로, 시각 목록 > 같은 개수 JPEG)
abstract interface class FilmThumbnailReader {
  Future<List<Uint8List>> read(String videoPath, List<Duration> times);
}

/// 필름 칸 계획 (#313): 칸 하나 = 영상 0.5초, 칸 수 8~80 (긴 영상은 칸 하나가 더 긴 시간)
abstract final class FilmStripPlan {
  static const double secondsPerCell = 0.5;
  static const int minimumCellCount = 8;
  static const int maximumCellCount = 80;

  static int cellCountFor(Duration videoDuration) {
    final double seconds =
        videoDuration.inMicroseconds / Duration.microsecondsPerSecond;
    return math.max(
      minimumCellCount,
      math.min(maximumCellCount, (seconds / secondsPerCell).ceil()),
    );
  }

  /// 칸마다 가운데 시각 (썸네일을 읽는 시각)
  static List<Duration> cellCenterTimes(Duration videoDuration) {
    final int cellCount = cellCountFor(videoDuration);
    return <Duration>[
      for (int cellIndex = 0; cellIndex < cellCount; cellIndex++)
        videoDuration * ((cellIndex + 0.5) / cellCount),
    ];
  }
}

final filmThumbnailReaderProvider = Provider<FilmThumbnailReader>(
  (Ref ref) => const ProVideoEditorFilmThumbnailReader(),
);

/// 영상 하나의 필름 썸네일 (편집 화면이 열린 동안 한 번 읽음, 실패하면 빈 칸)
final filmThumbnailsProvider = FutureProvider.autoDispose
    .family<List<Uint8List>, ({String videoPath, Duration videoDuration})>((
      Ref ref,
      ({String videoPath, Duration videoDuration}) video,
    ) async {
      try {
        return await ref
            .read(filmThumbnailReaderProvider)
            .read(
              video.videoPath,
              FilmStripPlan.cellCenterTimes(video.videoDuration),
            );
      } catch (error) {
        AppLogger.warning(
          'film strip',
          'thumbnail read failed : reason=${FailureReasonClassifier.classify(error).name}',
          error: error,
        );
        return const <Uint8List>[];
      }
    });
