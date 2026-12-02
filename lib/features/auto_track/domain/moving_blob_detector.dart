import 'dart:math' as math;
import 'dart:typed_data';

import 'gray_image_operations.dart';
import 'pixel_component.dart';

/// 한 프레임에만 나타난 작은 물체: 위치, 면적, 앞뒤 프레임보다 밝은지, 길쭉한 방향과 길이
/// 노출이 긴 영상에서 빠른 공은 진행 방향으로 늘어진 줄로 찍힘
class MovingBlob {
  const MovingBlob({
    required this.centerX,
    required this.centerY,
    required this.area,
    required this.isBrighter,
    required this.axisX,
    required this.axisY,
    required this.length,
    required this.width,
  });

  final double centerX;
  final double centerY;
  final int area;
  final bool isBrighter;
  // 가장 길게 퍼진 방향 (단위 벡터)
  final double axisX;
  final double axisY;
  // 그 방향으로의 길이와 수직 방향 폭 (픽셀)
  final double length;
  final double width;

  /// 폭 대비 길이 (점은 1 근처, 줄은 큼)
  double get elongation => length / width;
}

/// 3프레임 차분: 앞뒤 프레임 모두와 다른 화소 > 작은 덩어리 목록
abstract final class MovingBlobDetector {
  // 물체 면적 범위 (픽셀): 노이즈 한 점 제외, 클럽·몸 같은 큰 움직임 제외
  static const int minimumBlobArea = 2;
  static const int maximumBlobArea = 500;
  // 차이 문턱: 하한(회색 단계)과 노이즈 표준편차 대비 배수
  static const double minimumDifferenceThreshold = 10;
  static const double noiseThresholdMultiplier = 5;
  // 중앙 절대 편차 > 표준편차 환산 계수
  static const double medianDeviationToSigma = 1.4826;

  /// 흐린 프레임 두 장의 차이 > 차이 문턱 (노이즈가 크면 문턱도 높임)
  static double estimateThreshold(
    Uint8List firstBlurred,
    Uint8List secondBlurred,
  ) {
    final double noiseSigma =
        medianDeviationToSigma *
        GrayImageOperations.medianAbsoluteDifference(
          firstBlurred,
          secondBlurred,
        ) /
        math.sqrt2;
    return math.max(
      minimumDifferenceThreshold,
      noiseThresholdMultiplier * noiseSigma,
    );
  }

  /// 3x3 흐림을 거친 앞·현재·뒤 프레임 > 현재 프레임에만 있는 물체
  static List<MovingBlob> detect({
    required Uint8List previousBlurred,
    required Uint8List currentBlurred,
    required Uint8List nextBlurred,
    required int width,
    required int height,
    required double threshold,
  }) {
    final Uint8List appearedMask = Uint8List(currentBlurred.length);
    for (int pixelIndex = 0; pixelIndex < currentBlurred.length; pixelIndex++) {
      final int current = currentBlurred[pixelIndex];
      final int toPrevious = (current - previousBlurred[pixelIndex]).abs();
      final int toNext = (current - nextBlurred[pixelIndex]).abs();
      if (math.min(toPrevious, toNext) > threshold) {
        appearedMask[pixelIndex] = 1;
      }
    }
    final List<MovingBlob> blobs = <MovingBlob>[];
    for (final PixelComponent component in PixelComponentFinder.find(
      appearedMask,
      width,
      height,
    ).components) {
      if (component.area < minimumBlobArea ||
          component.area > maximumBlobArea) {
        continue;
      }
      double brightnessGain = 0;
      double spreadXX = 0, spreadXY = 0, spreadYY = 0;
      for (final int pixelIndex in component.pixelIndices) {
        brightnessGain +=
            currentBlurred[pixelIndex] -
            (previousBlurred[pixelIndex] + nextBlurred[pixelIndex]) / 2;
        final double offsetX = pixelIndex % width - component.centerX;
        final double offsetY = pixelIndex ~/ width - component.centerY;
        spreadXX += offsetX * offsetX;
        spreadXY += offsetX * offsetY;
        spreadYY += offsetY * offsetY;
      }
      // 화소 분포의 주축 방향 (2x2 공분산의 큰 고유벡터)
      final double axisAngle =
          0.5 * math.atan2(2 * spreadXY, spreadXX - spreadYY);
      final double axisX = math.cos(axisAngle);
      final double axisY = math.sin(axisAngle);
      double lowestAlong = 0,
          highestAlong = 0,
          lowestAcross = 0,
          highestAcross = 0;
      for (final int pixelIndex in component.pixelIndices) {
        final double offsetX = pixelIndex % width - component.centerX;
        final double offsetY = pixelIndex ~/ width - component.centerY;
        final double along = offsetX * axisX + offsetY * axisY;
        final double across = offsetY * axisX - offsetX * axisY;
        lowestAlong = math.min(lowestAlong, along);
        highestAlong = math.max(highestAlong, along);
        lowestAcross = math.min(lowestAcross, across);
        highestAcross = math.max(highestAcross, across);
      }
      blobs.add(
        MovingBlob(
          centerX: component.centerX,
          centerY: component.centerY,
          area: component.area,
          isBrighter: brightnessGain > 0,
          axisX: axisX,
          axisY: axisY,
          length: highestAlong - lowestAlong + 1,
          width: highestAcross - lowestAcross + 1,
        ),
      );
    }
    return blobs;
  }
}
