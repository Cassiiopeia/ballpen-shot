import 'dart:math' as math;
import 'dart:typed_data';

import 'elliptical_opening.dart';
import 'foot_roi_settings.dart';
import 'gray_frame.dart';
import 'pixel_component.dart';
import 'spot_contrast.dart';

/// 정지 공 후보 (관심 영역 좌표, px): 중심, 지름, 배경 제거 대비, 상자 채움 비율
typedef RestSpot = ({
  double x,
  double y,
  int diameter,
  double topHat,
  double fill,
});

/// 임팩트 전 중앙값 평면 > 배경 제거(원판 열림) > 문턱 단계별 작은 원형 덩어리
abstract final class RestSpotFinder {
  /// minimumDiameter: 지름 하한 (px, 기본 = 고정 하한)
  static List<RestSpot> find(
    GrayFrame median, {
    int minimumDiameter = FootRoiSettings.minimumBallDiameter,
  }) {
    final int width = median.width, height = median.height;
    final Uint8List background = EllipticalOpening.open(
      median.pixels,
      width,
      height,
      FootRoiSettings.topHatRadius,
    );
    final Uint8List topHat = Uint8List(width * height);
    for (int index = 0; index < topHat.length; index++) {
      topHat[index] = math.max(0, median.pixels[index] - background[index]);
    }
    final List<RestSpot> spots = <RestSpot>[];
    final Uint8List mask = Uint8List(width * height);
    for (final double step in FootRoiSettings.topHatThresholdSteps) {
      final double threshold = FootRoiSettings.minimumTopHat * step;
      for (int index = 0; index < mask.length; index++) {
        mask[index] = topHat[index] >= threshold ? 1 : 0;
      }
      for (final PixelComponent component in PixelComponentFinder.find(
        mask,
        width,
        height,
      ).components) {
        final RestSpot? spot = _toSpot(
          component,
          topHat,
          width,
          minimumDiameter,
        );
        if (spot != null &&
            !spots.any((RestSpot kept) => _isSame(kept, spot))) {
          spots.add(spot);
        }
      }
    }
    spots.sort(
      (RestSpot first, RestSpot second) =>
          second.topHat.compareTo(first.topHat),
    );
    return spots.take(FootRoiSettings.maximumSpotCandidates).toList();
  }

  static bool _isSame(RestSpot first, RestSpot second) =>
      (first.x - second.x).abs() < FootRoiSettings.duplicateDistance &&
      (first.y - second.y).abs() < FootRoiSettings.duplicateDistance;

  /// 크기·가로세로 비·채움 검사를 통과한 덩어리 > 후보 (대비 = 상자 안 80 백분위)
  static RestSpot? _toSpot(
    PixelComponent component,
    Uint8List topHat,
    int width,
    int minimumDiameter,
  ) {
    final int boxWidth = component.boxWidth, boxHeight = component.boxHeight;
    final int diameter = math.max(boxWidth, boxHeight);
    final double fill = component.area / (boxWidth * boxHeight);
    if (diameter < minimumDiameter ||
        diameter > FootRoiSettings.maximumBallDiameter ||
        diameter / math.max(1, math.min(boxWidth, boxHeight)) >
            FootRoiSettings.maximumAspect ||
        fill < FootRoiSettings.minimumFill) {
      return null;
    }
    return (
      x: component.centerX,
      y: component.centerY,
      diameter: diameter,
      topHat: SpotContrast.boxPercentile(
        topHat,
        width,
        component.left,
        component.top,
        boxWidth,
        boxHeight,
        0.8,
      ),
      fill: fill,
    );
  }
}
