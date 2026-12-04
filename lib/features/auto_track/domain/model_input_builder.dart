import 'dart:math' as math;
import 'dart:typed_data';

import 'plane_transform.dart';

/// 컬러 영역 한 장: RGB 화소(행 우선, 3바이트), 영상 프레임 좌표의 왼쪽 위
class RgbPlane {
  const RgbPlane({
    required this.width,
    required this.height,
    required this.rgb,
    this.left = 0,
    this.top = 0,
  });

  final int width;
  final int height;
  final Uint8List rgb;
  final int left;
  final int top;
}

/// 모델 입력 만들기: 정렬(이중선형, 범위 밖 0) > 1/2 축소 > 3프레임 9채널 0..1 (원본: extract.py, m5_flight_e2e 영역 추출)
/// 보간 소수부는 1/32 단위 (cv2 INTER_LINEAR 표와 같은 양자화)
abstract final class ModelInputBuilder {
  static const int _channels = 3;
  static const int _framesPerInput = 3;
  static const double _interpolationSteps = 32;

  /// 기준 > 프레임 변환으로 기준 좌표 띠 정렬 > 2x2 평균 축소 띠 (어드레스 입력 프레임)
  static RgbPlane toAlignedHalfBand(
    RgbPlane source, {
    required PlaneTransform transform,
    required int bandLeft,
    required int bandTop,
    required int bandWidth,
    required int bandHeight,
  }) => _halve(
    warpBox(
      source,
      transform,
      boxLeft: bandLeft,
      boxTop: bandTop,
      width: bandWidth,
      height: bandHeight,
    ).rgb,
    bandWidth,
    bandHeight,
  );

  /// 세 장의 같은 범위 > [9, height, width] 0..1 (범위 밖 0)
  static Float32List stackCrop(
    List<RgbPlane> frames, {
    required int left,
    required int top,
    required int width,
    required int height,
  }) {
    final Float32List stacked = Float32List(
      _framesPerInput * _channels * width * height,
    );
    final int planeSize = width * height;
    for (int frameOrder = 0; frameOrder < _framesPerInput; frameOrder++) {
      final RgbPlane frame = frames[frameOrder];
      for (int row = 0; row < height; row++) {
        final int sourceRow = top + row;
        if (sourceRow < 0 || sourceRow >= frame.height) continue;
        for (int column = 0; column < width; column++) {
          final int sourceColumn = left + column;
          if (sourceColumn < 0 || sourceColumn >= frame.width) continue;
          final int sourceIndex = (sourceRow * frame.width + sourceColumn) * 3;
          final int target = row * width + column;
          for (int channel = 0; channel < _channels; channel++) {
            stacked[(frameOrder * _channels + channel) * planeSize + target] =
                frame.rgb[sourceIndex + channel] / 255;
          }
        }
      }
    }
    return stacked;
  }

  /// 원본 영역 + 기준 > 프레임 변환 > 기준 좌표 상자 정렬 RGB (비행 영역 프레임, 범위 밖 0)
  static RgbPlane warpBox(
    RgbPlane source,
    PlaneTransform transform, {
    required int boxLeft,
    required int boxTop,
    required int width,
    required int height,
  }) {
    final Uint8List warped = Uint8List(width * height * _channels);
    final _Sampler sampler = _Sampler(source);
    for (int row = 0; row < height; row++) {
      for (int column = 0; column < width; column++) {
        final ({double x, double y}) framePoint = transform.apply(
          (boxLeft + column).toDouble(),
          (boxTop + row).toDouble(),
        );
        sampler.writeTo(
          warped,
          (row * width + column) * _channels,
          framePoint.x,
          framePoint.y,
        );
      }
    }
    return RgbPlane(width: width, height: height, rgb: warped);
  }

  /// 2x2 평균 (반올림, cv2 INTER_AREA 2배 축소와 같음)
  static RgbPlane _halve(Uint8List full, int width, int height) {
    final int halfWidth = width ~/ 2, halfHeight = height ~/ 2;
    final Uint8List half = Uint8List(halfWidth * halfHeight * _channels);
    for (int row = 0; row < halfHeight; row++) {
      final int upper = row * 2 * width, lower = upper + width;
      for (int column = 0; column < halfWidth; column++) {
        final int left = column * 2;
        for (int channel = 0; channel < _channels; channel++) {
          final int sum =
              full[(upper + left) * _channels + channel] +
              full[(upper + left + 1) * _channels + channel] +
              full[(lower + left) * _channels + channel] +
              full[(lower + left + 1) * _channels + channel];
          half[(row * halfWidth + column) * _channels + channel] =
              (sum + 2) >> 2;
        }
      }
    }
    return RgbPlane(width: halfWidth, height: halfHeight, rgb: half);
  }
}

/// 영상 프레임 좌표 > 영역 화소 이중선형 표본 (범위 밖 이웃은 0)
class _Sampler {
  _Sampler(this.plane);

  final RgbPlane plane;

  void writeTo(Uint8List target, int offset, double frameX, double frameY) {
    final double x = frameX - plane.left, y = frameY - plane.top;
    final double scaledX = (x * ModelInputBuilder._interpolationSteps)
        .roundToDouble();
    final double scaledY = (y * ModelInputBuilder._interpolationSteps)
        .roundToDouble();
    final int column = (scaledX / ModelInputBuilder._interpolationSteps)
        .floor();
    final int row = (scaledY / ModelInputBuilder._interpolationSteps).floor();
    final double fractionX =
        scaledX / ModelInputBuilder._interpolationSteps - column;
    final double fractionY =
        scaledY / ModelInputBuilder._interpolationSteps - row;
    for (int channel = 0; channel < 3; channel++) {
      final double interpolated =
          _at(column, row, channel) * (1 - fractionX) * (1 - fractionY) +
          _at(column + 1, row, channel) * fractionX * (1 - fractionY) +
          _at(column, row + 1, channel) * (1 - fractionX) * fractionY +
          _at(column + 1, row + 1, channel) * fractionX * fractionY;
      target[offset + channel] = math.min(255, interpolated.round());
    }
  }

  int _at(int column, int row, int channel) {
    if (column < 0 || row < 0 || column >= plane.width || row >= plane.height) {
      return 0;
    }
    return plane.rgb[(row * plane.width + column) * 3 + channel];
  }
}
