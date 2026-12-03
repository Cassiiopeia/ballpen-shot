import 'dart:math' as math;
import 'dart:typed_data';

import 'aligned_region_plane.dart';
import 'foot_roi_settings.dart';
import 'gray_frame.dart';
import 'spot_contrast.dart';

/// 기준 공 모양(임팩트 전 중앙값 조각)이 다른 프레임의 반경 안에 다시 보이는지 판정
class SpotPresenceMatcher {
  SpotPresenceMatcher({
    required GrayFrame median,
    required this.centerX,
    required this.centerY,
    required this.diameter,
    required this.referenceContrast,
  }) : _half = (diameter * 0.8).toInt() + 2 {
    final int side = 2 * _half + 1;
    _template = Float64List(side * side);
    double sum = 0;
    for (int row = 0; row < side; row++) {
      for (int column = 0; column < side; column++) {
        final int pixel =
            median.pixels[(centerY - _half + row) * median.width +
                centerX -
                _half +
                column];
        _template[row * side + column] = pixel.toDouble();
        sum += pixel;
      }
    }
    double squared = 0;
    for (int index = 0; index < _template.length; index++) {
      _template[index] -= sum / _template.length;
      squared += _template[index] * _template[index];
    }
    _templateNorm = math.sqrt(squared);
  }

  /// 중앙값 평면에서 모양 조각을 잘라낼 수 있는 위치인지
  static bool canCut(GrayFrame median, int centerX, int centerY, int diameter) {
    final int half = (diameter * 0.8).toInt() + 2;
    return centerX - half >= 0 &&
        centerY - half >= 0 &&
        centerX + half < median.width &&
        centerY + half < median.height;
  }

  // 대비를 다시 재는 탐색 반경 (px)
  static const int contrastSearchRadius = 2;

  final int centerX;
  final int centerY;
  final int diameter;
  final double referenceContrast;
  final int _half;
  late final Float64List _template;
  late final double _templateNorm;

  /// 반경 안 최고 정규화 상관 위치 > 모양·대비가 모두 맞으면 존재. 화면 밖이면 null
  bool? isPresent(
    AlignedRegionPlane plane,
    int regionWidth,
    int regionHeight,
    int radius,
  ) {
    final int reach = _half + radius;
    if (centerX - reach < 0 ||
        centerY - reach < 0 ||
        centerX + reach >= regionWidth ||
        centerY + reach >= regionHeight) {
      return null;
    }
    final int side = 2 * reach + 1;
    final Uint8List patch = Uint8List(side * side);
    plane.copyPatch(centerX - reach, centerY - reach, side, side, patch);
    double best = -1;
    int bestX = 0, bestY = 0;
    for (int y = -radius; y <= radius; y++) {
      for (int x = -radius; x <= radius; x++) {
        final double score = _correlate(patch, side, reach + x, reach + y);
        if (score > best) {
          best = score;
          bestX = x;
          bestY = y;
        }
      }
    }
    if (best < FootRoiSettings.minimumShapeCorrelation) return false;
    return _hasContrast(
      plane,
      centerX + bestX,
      centerY + bestY,
      regionWidth,
      regionHeight,
    );
  }

  /// 모양이 맞은 자리의 둘레 대비가 기준의 일정 비율 이상인지 (둘레가 화면 밖이면 아님)
  bool _hasContrast(
    AlignedRegionPlane plane,
    int foundX,
    int foundY,
    int regionWidth,
    int regionHeight,
  ) {
    final int margin = contrastSearchRadius + 2 * diameter + 2;
    if (foundX - margin < 0 ||
        foundY - margin < 0 ||
        foundX + margin >= regionWidth ||
        foundY + margin >= regionHeight) {
      return false;
    }
    final int side = 2 * margin + 1;
    final Uint8List patch = Uint8List(side * side);
    plane.copyPatch(foundX - margin, foundY - margin, side, side, patch);
    final double? strength = SpotContrast.blobStrength(
      GrayFrame(width: side, height: side, pixels: patch, timeSeconds: 0),
      margin,
      margin,
      diameter,
      contrastSearchRadius,
    );
    return strength != null &&
        strength >= referenceContrast * FootRoiSettings.matchContrastRatio;
  }

  double _correlate(Uint8List patch, int patchSide, int x, int y) {
    final int side = 2 * _half + 1;
    double dot = 0;
    int sum = 0, squared = 0, index = 0;
    for (int row = 0; row < side; row++) {
      int source = (y - _half + row) * patchSide + x - _half;
      for (int column = 0; column < side; column++, source++, index++) {
        final int pixel = patch[source];
        dot += _template[index] * pixel;
        sum += pixel;
        squared += pixel * pixel;
      }
    }
    final double variance = squared - sum * sum / (side * side);
    if (variance <= 0 || _templateNorm <= 0) return 0;
    return dot / (_templateNorm * math.sqrt(variance));
  }
}
