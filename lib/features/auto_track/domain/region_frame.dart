import 'gray_frame.dart';

/// 원본 해상도 화소 영역 (왼쪽 위 포함, 크기는 px)
class PixelRegion {
  const PixelRegion({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final int left;
  final int top;
  final int width;
  final int height;
}

/// 원본 해상도 영역 한 장: 밝기 평면(RGB 최댓값: 흰·색 공)과 파랑 평면(누런 잔디 위 역광 공)
class RegionFrame {
  const RegionFrame({required this.brightness, required this.blue});

  final GrayFrame brightness;
  final GrayFrame blue;
}
