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

/// 공 존재 측정: 기준 위치 주변 2픽셀까지 옮겨 보며 (안쪽 원 평균 - 바깥 고리 중앙값)의 최댓값
/// 기준 위치 따라가기: 공이 온전히 보이는 프레임의 최댓값 위치로 기준을 옮김 (정지 위치에서 최대 drift 픽셀)
/// 흔들림 보정은 전역 정수 픽셀 추정이라 스윙 중 몸 움직임에 끌려 공이 화면에서 몇 픽셀 밀릴 수 있음 (#62)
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
  // 기준 위치를 옮기는 존재 정도 (첫 프레임 대비 비율): 공이 온전히 보일 때만 따라감
  static const double followPresenceRatio = 0.9;
  // 한 프레임에 기준 위치를 옮기는 최대 픽셀 (보정 오차는 천천히 쌓이고 발사는 빠름)
  static const int followStepPixels = 1;
  // 기준 위치가 정지 위치에서 벗어날 수 있는 범위 (픽셀): 실영상 스윙 중 보정 오차 최대 4px
  static const int swingDriftPixels = 4;

  /// 공 주변 조각이 영상 밖으로 나가면 null
  /// searchRadius: 기준 위치 주변을 옮겨 보는 범위 (픽셀)
  /// maximumDriftPixels: 기준 위치가 정지 위치에서 벗어날 수 있는 범위 (픽셀, 0이면 고정)
  /// 첫 프레임은 공이 있는 프레임이어야 함 (따라가기 기준)
  static BallPresenceSeries? measure(
    List<GrayFrame> frames,
    RestBall restBall, {
    int searchRadius = searchRadiusPixels,
    int maximumDriftPixels = 0,
  }) {
    final int centerColumn = restBall.centerX.round();
    final int centerRow = restBall.centerY.round();
    final int halfSize =
        (ringEndRatio * restBall.diameter).ceil() +
        patchMarginPixels +
        maximumDriftPixels;
    final int width = frames.first.width;
    if (centerColumn - halfSize < 0 ||
        centerRow - halfSize < 0 ||
        centerColumn + halfSize >= width ||
        centerRow + halfSize >= frames.first.height) {
      return null;
    }
    final _OffsetMaskCache masks = _OffsetMaskCache(
      halfSize: halfSize,
      diameter: restBall.diameter,
      frameWidth: width,
    );
    final Float64List presence = Float64List(frames.length);
    final Float64List surroundings = Float64List(frames.length);
    final int centerIndex = centerRow * width + centerColumn;
    // 따라가는 기준 위치 (정지 위치 기준 상대 픽셀)
    int anchorX = 0, anchorY = 0;
    double referencePresence = double.infinity;
    for (int frameIndex = 0; frameIndex < frames.length; frameIndex++) {
      final Uint8List pixels = frames[frameIndex].pixels;
      final _OffsetPresence best = _findBestOffset(
        pixels,
        centerIndex,
        masks,
        anchorX,
        anchorY,
        searchRadius,
        searchRadius + maximumDriftPixels,
      );
      presence[frameIndex] = best.presence;
      surroundings[frameIndex] = _median(
        pixels,
        centerIndex,
        masks.maskAt(anchorX, anchorY).ringOffsets,
      );
      if (frameIndex == 0) referencePresence = math.max(best.presence, 1);
      if (maximumDriftPixels > 0 &&
          best.presence >= followPresenceRatio * referencePresence) {
        anchorX = _stepToward(anchorX, best.offsetX, maximumDriftPixels);
        anchorY = _stepToward(anchorY, best.offsetY, maximumDriftPixels);
      }
    }
    return BallPresenceSeries(presence: presence, surroundings: surroundings);
  }

  /// 기준 위치 한 축을 목표 쪽으로 최대 1px 이동 (정지 위치에서 limit 픽셀 이내)
  static int _stepToward(int anchor, int target, int limit) =>
      (anchor + (target - anchor).clamp(-followStepPixels, followStepPixels))
          .clamp(-limit, limit);

  /// 기준 위치 주변 탐색 범위 안에서 존재 정도가 가장 큰 위치 (정지 위치에서 limit 픽셀 이내)
  static _OffsetPresence _findBestOffset(
    Uint8List pixels,
    int centerIndex,
    _OffsetMaskCache masks,
    int anchorX,
    int anchorY,
    int searchRadius,
    int limit,
  ) {
    _OffsetPresence best = const _OffsetPresence(0, 0, double.negativeInfinity);
    for (int stepX = -searchRadius; stepX <= searchRadius; stepX++) {
      for (int stepY = -searchRadius; stepY <= searchRadius; stepY++) {
        final int offsetX = anchorX + stepX;
        final int offsetY = anchorY + stepY;
        if (offsetX.abs() > limit || offsetY.abs() > limit) continue;
        final _OffsetMask mask = masks.maskAt(offsetX, offsetY);
        final double candidatePresence =
            _mean(pixels, centerIndex, mask.innerOffsets) -
            _median(pixels, centerIndex, mask.ringOffsets);
        if (candidatePresence > best.presence) {
          best = _OffsetPresence(offsetX, offsetY, candidatePresence);
        }
      }
    }
    return best;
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

/// 탐색 위치 하나의 존재 정도
class _OffsetPresence {
  const _OffsetPresence(this.offsetX, this.offsetY, this.presence);

  final int offsetX;
  final int offsetY;
  final double presence;
}

/// 탐색 위치별 안쪽 원·바깥 고리 화소 (처음 쓸 때 한 번 만듦)
class _OffsetMaskCache {
  _OffsetMaskCache({
    required this.halfSize,
    required this.diameter,
    required this.frameWidth,
  });

  final int halfSize;
  final double diameter;
  final int frameWidth;
  final Map<int, _OffsetMask> _maskByKey = <int, _OffsetMask>{};

  _OffsetMask maskAt(int offsetX, int offsetY) => _maskByKey.putIfAbsent(
    offsetX * 1000 + offsetY,
    () => _OffsetMask.build(offsetX, offsetY, halfSize, diameter, frameWidth),
  );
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
