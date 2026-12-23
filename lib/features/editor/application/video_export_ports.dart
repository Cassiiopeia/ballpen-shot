import 'package:flutter/foundation.dart';

/// 파일로 저장된 겹침 그림 한 장과 보이는 구간
@immutable
class OverlayFrameFile {
  const OverlayFrameFile({
    required this.filePath,
    this.startTime,
    this.endTime,
  });

  final String filePath;
  // null: 영상 처음부터 끝까지
  final Duration? startTime;
  final Duration? endTime;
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
/// 영상 전체 크기의 로고 겹침 그림 만들기
abstract interface class LogoOverlayRasterizer {
  Future<void> writeToFile({
    required int widthPixels,
    required int heightPixels,
    required bool isMirrored,
    required String filePath,
  });
}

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
    // 영상 끝 뒤에 마지막 프레임을 늘려 붙일 시간 (출력 영상 시간, 없으면 0)
    required Duration lastFrameHoldDuration,
    // 원본 영상 길이 (마지막 프레임 위치 계산용)
    required Duration sourceDuration,
    // 남길 구간 (null: 처음부터 / 끝까지), 구간 밖은 읽지 않음
    required Duration? trimStart,
    required Duration? trimEnd,
    required ValueChanged<double> onProgress,
  });

  /// 만든 영상들을 순서대로 한 영상으로 (크기가 다르면 첫 영상 크기에 맞춤)
  Future<void> join({
    required List<String> videoPaths,
    required String outputVideoPath,
    required ValueChanged<double> onProgress,
  });

  Future<void> cancel();
}

/// 내보낸 영상 전달: 사진 보관함 저장, 공유 시트
abstract interface class ExportedVideoDelivery {
  Future<void> saveToGallery(String videoPath);

  Future<void> share(String videoPath);
}

/// 내보낼 원본 영상 정보: 길이, 짧은 변(예상 크기 계산용), 파일 크기, 프레임률(모르면 0)
@immutable
class ExportSourceVideoInfo {
  const ExportSourceVideoInfo({
    required this.duration,
    required this.shortSidePixels,
    required this.fileBytes,
    this.framesPerSecond = 0,
  });

  final Duration duration;
  final int shortSidePixels;
  final int fileBytes;
  final double framesPerSecond;
}

/// 원본 영상 정보 읽기: 플레이어 없이 파일만으로 (보관함처럼 영상을 열지 않은 곳에서 사용)
abstract interface class ExportSourceVideoReader {
  Future<ExportSourceVideoInfo> read(String videoPath);
}
