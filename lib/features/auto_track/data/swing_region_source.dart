import '../domain/region_frame.dart';
import 'swing_frame_source.dart';

/// 원본 해상도 영역 읽기 계약 (읽을 수 있는 소스만 구현, 없으면 발밑 영역 판정을 건너뜀)
abstract class SwingRegionSource {
  /// 영역 좌표의 기준 화면 크기 (회전 반영, 긴 변 상한 적용)
  Future<SourceSize> readSourceSize();

  /// 프레임 번호 목록 > 영역만 남긴 평면 (원본 전체 화면은 자른 뒤 버림)
  Future<List<RegionFrame>> readRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  );
}

typedef SourceSize = ({int width, int height});
