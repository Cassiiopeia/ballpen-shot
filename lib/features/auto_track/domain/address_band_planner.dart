import 'dart:math' as math;

import 'ball_model_settings.dart';
import 'plane_transform.dart';
import 'region_frame.dart';

/// 어드레스 모델 띠 계획: 기준 좌표 발밑 띠 > 프레임별 변환을 덮는 원본 읽기 영역 (원본: extract.band_box)
abstract final class AddressBandPlanner {
  // 읽기 영역에 더하는 보간 여유 (원본 px)
  static const int readMarginPixels = 2;

  /// 원본 크기 > 기준 좌표 띠 (가로 가운데, 축소 뒤 8의 배수)
  static PixelRegion bandOf(int width, int height) {
    const int unit = BallModelSettings.bandUnitPixels;
    final int top = (height * BallModelSettings.bandTopRatio).toInt();
    final int bandHeight =
        ((height * BallModelSettings.bandBottomRatio).toInt() - top) ~/
        unit *
        unit;
    final int bandWidth = width ~/ unit * unit;
    return PixelRegion(
      left: (width - bandWidth) ~/ 2,
      top: top,
      width: bandWidth,
      height: bandHeight,
    );
  }

  /// 띠 네 모서리를 모든 프레임 변환(기준 > 프레임)으로 옮긴 외곽 + 여유 > 원본 화면 안
  static PixelRegion readAreaOf(
    PixelRegion band,
    List<PlaneTransform> transforms, {
    required int width,
    required int height,
  }) {
    double left = double.infinity, top = double.infinity;
    double right = -double.infinity, bottom = -double.infinity;
    for (final PlaneTransform transform in transforms) {
      for (final (int, int) corner in <(int, int)>[
        (band.left, band.top),
        (band.left + band.width, band.top),
        (band.left, band.top + band.height),
        (band.left + band.width, band.top + band.height),
      ]) {
        final ({double x, double y}) moved = transform.apply(
          corner.$1.toDouble(),
          corner.$2.toDouble(),
        );
        left = math.min(left, moved.x);
        top = math.min(top, moved.y);
        right = math.max(right, moved.x);
        bottom = math.max(bottom, moved.y);
      }
    }
    final int clippedLeft = (left.floor() - readMarginPixels).clamp(0, width);
    final int clippedTop = (top.floor() - readMarginPixels).clamp(0, height);
    return PixelRegion(
      left: clippedLeft,
      top: clippedTop,
      width: (right.ceil() + readMarginPixels).clamp(0, width) - clippedLeft,
      height: (bottom.ceil() + readMarginPixels).clamp(0, height) - clippedTop,
    );
  }
}
