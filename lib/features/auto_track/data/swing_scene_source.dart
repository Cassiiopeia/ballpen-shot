import '../domain/gray_frame.dart';
import 'swing_frame_source.dart';
import 'swing_region_source.dart';

/// 원본 해상도 전체 화면 회색 읽기 계약 (#135 카메라 움직임, 읽을 수 있는 소스만 구현, 없으면 화면 고정)
abstract class SwingSceneSource {
  /// 프레임 번호 목록 > 원본 해상도(긴 변 상한 적용) 밝기 프레임 (시각 = 번호 / fps)
  Future<List<GrayFrame>> readSceneFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  );

  /// 장면 프레임 크기 (회전 반영, 긴 변 상한 적용)
  Future<SourceSize> readSourceSize();
}
