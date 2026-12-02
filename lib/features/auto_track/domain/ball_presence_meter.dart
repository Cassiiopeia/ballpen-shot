import 'dart:math' as math;
import 'dart:typed_data';

import 'gray_frame.dart';
import 'rest_ball.dart';

/// 프레임별 공 존재 측정값: 존재 정도(밝기 차)와 공 주변 바닥 밝기
class BallPresenceSeries {
  const BallPresenceSeries({
    required this.presence,
    required this.surroundings,
  });

  // 안쪽 원 평균 - 바깥 고리 중앙값 (정규화 전, 회색 단계)
  final Float64List presence;
  // 바깥 고리 중앙값 (회색 단계)
  final Float64List surroundings;
}

/// 공 존재 측정: 정지 위치 주변 2픽셀까지 옮겨 보며 (안쪽 원 평균 - 바깥 고리 중앙값)의 최댓값
abstract final class BallPresenceMeter {
  // 흔들림 대비 탐색 범위 (픽셀)
  static const int searchRadiusPixels = 2;
  // 안쪽 원 반지름: 지름 대비 비율과 하한 (픽셀)
  static const double innerRadiusRatio = 0.35;
  static const double minimumInnerRadius = 1.5;
  // 바깥 고리 범위 (지름 대비 비율)
  static const double ringStartRatio = 1.3;
  static const double ringEndRatio = 1.8;
  // 조각 여유 (픽셀)
  static const int patchMarginPixels = 3;

  /// 공 주변 조각이 영상 밖으로 나가면 null
  /// searchRadius: 정지 위치 주변을 옮겨 보는 범위 (픽셀)
  static BallPresenceSeries? measure(
    List<GrayFrame> frames,
    RestBall restBall, {
    int searchRadius = searchRadiusPixels,
  }) {
    final int centerColumn = restBall.centerX.round();
    final int centerRow = restBall.centerY.round();
    final double diameter = restBall.diameter;
    final int halfSize = (ringEndRatio * diameter).ceil() + patchMarginPixels;
    final int width = frames.first.width;
    final int height = frames.first.height;
    if (centerColumn - halfSize < 0 ||
        centerRow - halfSize < 0 ||
        centerColumn + halfSize >= width ||
        centerRow + halfSize >= height) {
      return null;
    }
    final List<_OffsetMask> offsetMasks = <_OffsetMask>[
      for (int offsetX = -searchRadius; offsetX <= searchRadius; offsetX++)
        for (int offsetY = -searchRadius; offsetY <= searchRadius; offsetY++)
          _OffsetMask.build(offsetX, offsetY, halfSize, diameter, width),
    ];
    final _OffsetMask centerMask = offsetMasks.firstWhere(
      (_OffsetMask mask) => mask.offsetX == 0 && mask.offsetY == 0,
    );
    final Float64List presence = Float64List(frames.length);
    final Float64List surroundings = Float64List(frames.length);
    final int centerIndex = centerRow * width + centerColumn;
    for (int frameIndex = 0; frameIndex < frames.length; frameIndex++) {
      final Uint8List pixels = frames[frameIndex].pixels;
      double bestPresence = double.negativeInfinity;
      for (final _OffsetMask mask in offsetMasks) {
        final double ringMedian = _median(
          pixels,
          centerIndex,
          mask.ringOffsets,
        );
        final double innerMean = _mean(pixels, centerIndex, mask.innerOffsets);
        bestPresence = math.max(bestPresence, innerMean - ringMedian);
        if (identical(mask, centerMask)) surroundings[frameIndex] = ringMedian;
      }
      presence[frameIndex] = bestPresence;
    }
    return BallPresenceSeries(presence: presence, surroundings: surroundings);
  }

  static double _mean(Uint8List pixels, int centerIndex, Int32List offsets) {
    int sum = 0;
    for (final int offset in offsets) {
      sum += pixels[centerIndex + offset];
    }
    return sum / offsets.length;
  }

  static double _median(Uint8List pixels, int centerIndex, Int32List offsets) {
    final Uint8List neighborBrightnesses = Uint8List(offsets.length);
    for (int valueIndex = 0; valueIndex < offsets.length; valueIndex++) {
      neighborBrightnesses[valueIndex] =
          pixels[centerIndex + offsets[valueIndex]];
    }
    neighborBrightnesses.sort();
    final int middle = neighborBrightnesses.length ~/ 2;
    return neighborBrightnesses.length.isOdd
        ? neighborBrightnesses[middle].toDouble()
        : (neighborBrightnesses[middle - 1] + neighborBrightnesses[middle]) / 2;
  }
}

/// 한 탐색 위치의 안쪽 원·바깥 고리 화소 (공 중심 화소 기준 상대 위치)
class _OffsetMask {
  const _OffsetMask(
    this.offsetX,
    this.offsetY,
    this.innerOffsets,
    this.ringOffsets,
  );

  factory _OffsetMask.build(
    int offsetX,
    int offsetY,
    int halfSize,
    double diameter,
    int frameWidth,
  ) {
    final double innerRadius = math.max(
      BallPresenceMeter.minimumInnerRadius,
      BallPresenceMeter.innerRadiusRatio * diameter,
    );
    final List<int> innerOffsets = <int>[];
    final List<int> ringOffsets = <int>[];
    for (int rowStep = -halfSize; rowStep <= halfSize; rowStep++) {
      for (int columnStep = -halfSize; columnStep <= halfSize; columnStep++) {
        final double distance = math.sqrt(
          math.pow(columnStep - offsetX, 2) + math.pow(rowStep - offsetY, 2),
        );
        final int relativeIndex = rowStep * frameWidth + columnStep;
        if (distance <= innerRadius) innerOffsets.add(relativeIndex);
        if (distance >= BallPresenceMeter.ringStartRatio * diameter &&
            distance <= BallPresenceMeter.ringEndRatio * diameter) {
          ringOffsets.add(relativeIndex);
        }
      }
    }
    return _OffsetMask(
      offsetX,
      offsetY,
      Int32List.fromList(innerOffsets),
      Int32List.fromList(ringOffsets),
    );
  }

  final int offsetX;
  final int offsetY;
  final Int32List innerOffsets;
  final Int32List ringOffsets;
}
