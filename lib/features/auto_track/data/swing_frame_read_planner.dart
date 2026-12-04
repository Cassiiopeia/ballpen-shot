import 'swing_frame_source.dart';

/// 곧 읽을 프레임 예고 계약 (#166, 네이티브 디코드 호출을 묶을 수 있는 소스만 구현): 결과는 예고 없이 읽을 때와 같음
abstract class SwingFrameReadPlanner {
  /// 곧 readGrayFrames 로 읽을 프레임 (videoInfo 의 분석 크기 기준)
  void planGrayFrames(List<int> frameIndices, SwingVideoInfo videoInfo);

  /// 곧 원본 해상도(영역·컬러 영역·장면)로 읽을 프레임
  void planSourceFrames(List<int> frameIndices);
}
