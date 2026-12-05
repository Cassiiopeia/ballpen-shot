import '../domain/gray_frame.dart';

/// 영상 기본 정보: fps, 길이, 분석 해상도
class SwingVideoInfo {
  const SwingVideoInfo({
    required this.framesPerSecond,
    required this.durationSeconds,
    required this.analysisWidth,
    required this.analysisHeight,
    this.videoStartSeconds = 0,
  });

  final double framesPerSecond;
  final double durationSeconds;
  // 소리 시간축에서 0번 프레임의 시각 (초, 시각으로 읽는 소스는 0)
  final double videoStartSeconds;
  // 긴 변을 분석 크기에 맞춘 프레임 크기 (픽셀)
  final int analysisWidth;
  final int analysisHeight;

  int get totalFrameCount => (durationSeconds * framesPerSecond).floor();

  /// 프레임 번호 > 프레임 표시 구간의 가운데 시각 (반올림으로 옆 프레임이 잡히지 않게)
  Duration frameMidpointTimeOf(int frameIndex) => Duration(
    microseconds:
        ((frameIndex + 0.5) / framesPerSecond * Duration.microsecondsPerSecond)
            .round(),
  );
}

/// 스윙 영상 프레임 읽기 계약: 기본 정보, 지정 프레임의 회색 화소
abstract class SwingFrameSource {
  // 분석 프레임 긴 변 (픽셀)
  static const int analysisLongSidePixels = 640;

  Future<SwingVideoInfo> readVideoInfo();

  /// 프레임 번호 목록 > 분석 해상도 회색 프레임 (시각 = 번호 / fps)
  Future<List<GrayFrame>> readGrayFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  );
}
