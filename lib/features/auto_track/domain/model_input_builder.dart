import 'dart:math' as math;
import 'dart:typed_data';

import 'align_kernel_bounds.dart';
import 'align_kernels.dart';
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
      if (AlignKernels.isUsable &&
          AlignKernelBounds.canReadRgb(
            rgb: frame.rgb,
            sourceWidth: frame.width,
            sourceHeight: frame.height,
            width: width,
            height: height,
          )) {
        AlignKernels.stackPlane(
          frame.rgb,
          frame.width,
          frame.height,
          left,
          top,
          width,
          height,
          Float32List.sublistView(
            stacked,
            frameOrder * _channels * planeSize,
            (frameOrder + 1) * _channels * planeSize,
          ),
        );
        continue;
      }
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
    if (AlignKernels.isUsable &&
        AlignKernelBounds.canReadRgb(
          rgb: source.rgb,
          sourceWidth: source.width,
          sourceHeight: source.height,
          width: width,
          height: height,
        ) &&
        AlignKernels.warpBox(
          source.rgb,
          source.width,
          source.height,
          source.left.toDouble(),
          source.top.toDouble(),
          Float64List.fromList(transform.matrix),
          boxLeft,
          boxTop,
          width,
          height,
          warped,
        )) {
      return RgbPlane(width: width, height: height, rgb: warped);
    }
    final _Sampler sampler = _Sampler(source);
    // 행렬 값·행마다 같은 곱은 반복 밖에서 한 번 (PlaneTransform.apply 와 같은 식·순서: 결과 비트 동일)
    final List<double> m = transform.matrix;
    final double m0 = m[0], m1 = m[1], m2 = m[2], m3 = m[3], m4 = m[4];
    final double m5 = m[5], m6 = m[6], m7 = m[7], m8 = m[8];
    for (int row = 0; row < height; row++) {
      final double y = (boxTop + row).toDouble();
      final double m1y = m1 * y, m4y = m4 * y, m7y = m7 * y;
      for (int column = 0; column < width; column++) {
        final double x = (boxLeft + column).toDouble();
        final double w = m6 * x + m7y + m8;
        sampler.writeTo(
          warped,
          (row * width + column) * _channels,
          (m0 * x + m1y + m2) / w,
          (m3 * x + m4y + m5) / w,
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
/// 소수부가 1/32 단위라 가중치 곱·합이 실수로도 오차 없음 > 정수 가중치(합 1024)로 같은 값을 계산 (#320)
class _Sampler {
  _Sampler(RgbPlane plane)
    : _rgb = plane.rgb,
      _width = plane.width,
      _height = plane.height,
      _left = plane.left.toDouble(),
      _top = plane.top.toDouble();

  static const double _steps = ModelInputBuilder._interpolationSteps;
  // 1/32 단위 정수 좌표 > 화소 (>> 5), 소수부 (& 31)
  static const int _stepShift = 5;
  static const int _stepMask = 31;
  static const int _stepCount = 32;
  // 가중치 합 1024 (32 x 32): 반올림 더하기 512, 나누기 >> 10
  static const int _weightShift = 10;
  static const int _roundingHalf = 512;

  final Uint8List _rgb;
  final int _width;
  final int _height;
  final double _left;
  final double _top;

  void writeTo(Uint8List target, int offset, double frameX, double frameY) {
    final int scaledX = ((frameX - _left) * _steps).round();
    final int scaledY = ((frameY - _top) * _steps).round();
    final int column = scaledX >> _stepShift;
    final int row = scaledY >> _stepShift;
    final int fractionX = scaledX & _stepMask;
    final int fractionY = scaledY & _stepMask;
    final int restX = _stepCount - fractionX, restY = _stepCount - fractionY;
    final int topLeftWeight = restX * restY;
    final int topRightWeight = fractionX * restY;
    final int bottomLeftWeight = restX * fractionY;
    final int bottomRightWeight = fractionX * fractionY;
    // 네 이웃이 모두 영역 안이면 바로 읽기, 아니면 밖 이웃 0 (같은 보간식)
    final bool isInside =
        column >= 0 && row >= 0 && column + 1 < _width && row + 1 < _height;
    final int topLeft = (row * _width + column) * 3;
    final int bottomLeft = topLeft + _width * 3;
    for (int channel = 0; channel < 3; channel++) {
      final int weightedSum = isInside
          ? _rgb[topLeft + channel] * topLeftWeight +
                _rgb[topLeft + 3 + channel] * topRightWeight +
                _rgb[bottomLeft + channel] * bottomLeftWeight +
                _rgb[bottomLeft + 3 + channel] * bottomRightWeight
          : _at(column, row, channel) * topLeftWeight +
                _at(column + 1, row, channel) * topRightWeight +
                _at(column, row + 1, channel) * bottomLeftWeight +
                _at(column + 1, row + 1, channel) * bottomRightWeight;
      target[offset + channel] = math.min(
        255,
        (weightedSum + _roundingHalf) >> _weightShift,
      );
    }
  }

  int _at(int column, int row, int channel) {
    if (column < 0 || row < 0 || column >= _width || row >= _height) {
      return 0;
    }
    return _rgb[(row * _width + column) * 3 + channel];
  }
}
