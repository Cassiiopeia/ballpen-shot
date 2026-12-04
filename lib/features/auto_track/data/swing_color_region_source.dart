import '../domain/model_input_builder.dart';
import '../domain/region_frame.dart';
import 'swing_frame_source.dart';
import 'swing_region_source.dart';

/// 원본 해상도 컬러 영역 읽기 계약 (#148 학습 모델 입력, 읽을 수 있는 소스만 구현, 없으면 규칙 방식)
abstract class SwingColorRegionSource implements SwingRegionSource {
  /// 프레임 번호 목록 > 영역 RGB (좌표는 readSourceSize 기준 화면, 원본 전체 화면은 자른 뒤 버림)
  Future<List<RgbPlane>> readColorRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  );
}
