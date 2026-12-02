import 'dart:typed_data';

import '../domain/gray_frame.dart';

/// 영상 기본 정보: fps, 길이, 분석 해상도
class SwingVideoInfo {
  const SwingVideoInfo({
    required this.framesPerSecond,
    required this.durationSeconds,
    required this.analysisWidth,
    required this.analysisHeight,
  });

  final double framesPerSecond;
  final double durationSeconds;
  // 긴 변을 분석 크기에 맞춘 프레임 크기 (픽셀)
  final int analysisWidth;
  final int analysisHeight;

  int get totalFrameCount => (durationSeconds * framesPerSecond).floor();
}

/// 스윙 영상 프레임 읽기 계약: 기본 정보, 지정 프레임의 회색 화소, 후보 장면 그림
abstract class SwingFrameSource {
  // 분석 프레임 긴 변 (픽셀)
  static const int analysisLongSidePixels = 640;

  Future<SwingVideoInfo> readVideoInfo();

  /// 프레임 번호 목록 > 분석 해상도 회색 프레임 (시각 = 번호 / fps)
  Future<List<GrayFrame>> readGrayFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  );

  /// 지정 시각 장면의 인코딩된 그림 (실패하면 null)
  Future<Uint8List?> readPreviewImage(double timeSeconds);
}
