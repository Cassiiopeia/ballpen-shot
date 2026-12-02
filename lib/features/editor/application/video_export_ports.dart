import 'package:flutter/foundation.dart';

/// 파일로 저장된 겹침 그림 한 장과 보이는 구간
@immutable
class OverlayFrameFile {
  const OverlayFrameFile({
    required this.filePath,
    required this.startTime,
    required this.endTime,
  });

  final String filePath;
  final Duration startTime;
  final Duration endTime;
}

/// 사용자가 내보내기를 취소해 중단됨 (실패가 아님)
class VideoExportCancelledException implements Exception {
  const VideoExportCancelledException();
}

/// 겹침 그림 만들기: 재생 시각의 궤적을 투명 배경 PNG 파일 한 장으로 저장
abstract interface class OverlayFrameRasterizer {
  Future<void> rasterizeToFile({
    required Duration sampleTime,
    required int widthPixels,
    required int heightPixels,
    required bool isMirrored,
    required String filePath,
  });
}

/// 영상 합성기: 원본 영상 + 겹침 그림 목록 > 새 영상 파일 (원본은 수정하지 않음)
abstract interface class VideoExportEngine {
  /// 취소되면 VideoExportCancelledException
  Future<void> render({
    required String sourceVideoPath,
    required String outputVideoPath,
    required List<OverlayFrameFile> overlayFrames,
    required bool isMirrored,
    // null: 원본 해상도 유지
    required int? targetShortSidePixels,
    required double playbackSpeedFactor,
    required ValueChanged<double> onProgress,
  });

  Future<void> cancel();
}

/// 내보낸 영상 전달: 사진 보관함 저장, 공유 시트
abstract interface class ExportedVideoDelivery {
  Future<void> saveToGallery(String videoPath);

  Future<void> share(String videoPath);
}
