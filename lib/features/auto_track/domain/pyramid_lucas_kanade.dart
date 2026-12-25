import 'dart:math' as math;
import 'dart:typed_data';

import 'align_kernel_bounds.dart';
import 'align_kernels.dart';
import 'corner_feature_detector.dart';
import 'optical_flow_pyramid.dart';

/// 피라미드 루카스-카나데 점 추적 (원본: OpenCV calcOpticalFlowPyrLK, 창 15x15·4층)
/// 맨 위 층부터: 앞 영상 창 밝기·기울기 > 반복(뒤 영상 차이로 이동 보정) > 다음 층 시작값 2배
abstract final class PyramidLucasKanade {
  // 창 한 변 (px), 피라미드 층 번호 상한 (flightlib 값)
  static const int windowSide = 15;
  static const int maximumLevel = 3;
  // 반복 상한, 이동 제곱 수렴 문턱 (0.01px 의 제곱)
  static const int maximumIterations = 30;
  static const double convergedStepSquared = 0.0001;
  // 창 최소 고유값 / 창 넓이 하한 (OpenCV 1e-4 를 밝기 1단위 기울기로 환산: x 1024)
  static const double minimumEigenvaluePerPixel = 0.1024;
  // 행렬식 하한 (OpenCV FLT_EPSILON 을 같은 단위로 환산: x 1024²)
  static const double minimumDeterminant = 1.1920929e-7 * 1024 * 1024;

  static const int _half = windowSide ~/ 2;
  static const int _area = windowSide * windowSide;

  /// from 의 점들 > to 에서의 위치 (추적 실패는 null)
  static List<FeaturePoint?> track(
    OpticalFlowPyramid from,
    OpticalFlowPyramid to,
    List<FeaturePoint> points,
  ) {
    if (AlignKernels.isUsable && points.isNotEmpty) {
      final List<FeaturePoint?>? tracked = _trackNative(from, to, points);
      if (tracked != null) return tracked;
    }
    final _WindowBuffers buffers = _WindowBuffers();
    return <FeaturePoint?>[
      for (final FeaturePoint point in points)
        _trackPoint(from, to, point, buffers),
    ];
  }

  /// track 과 같은 계산을 층마다 C 로 (좌표가 수가 아니거나 버퍼가 작으면 null > Dart)
  static List<FeaturePoint?>? _trackNative(
    OpticalFlowPyramid from,
    OpticalFlowPyramid to,
    List<FeaturePoint> points,
  ) {
    final int count = points.length;
    final Float64List start = Float64List(count * 2);
    final Float64List next = Float64List(count * 2);
    final Uint8List tracked = Uint8List(count);
    for (int level = maximumLevel; level >= 0; level--) {
      final OpticalFlowLevel source = from.levels[level];
      final OpticalFlowLevel target = to.levels[level];
      final double scale = 1 / (1 << level);
      for (int index = 0; index < count; index++) {
        start[index * 2] = points[index].x * scale - _half;
        start[index * 2 + 1] = points[index].y * scale - _half;
        if (level == maximumLevel) {
          next[index * 2] = start[index * 2];
          next[index * 2 + 1] = start[index * 2 + 1];
        } else {
          next[index * 2] = next[index * 2] * 2 + _half;
          next[index * 2 + 1] = next[index * 2 + 1] * 2 + _half;
        }
      }
      if (!AlignKernelBounds.holds(source.pixels, source.width, source.height) ||
          !AlignKernelBounds.holds(target.pixels, target.width, target.height) ||
          !AlignKernels.trackLevel(
            fromPixels: source.pixels,
            gradientX: source.gradientX,
            gradientY: source.gradientY,
            fromWidth: source.width,
            fromHeight: source.height,
            toPixels: target.pixels,
            toWidth: target.width,
            toHeight: target.height,
            start: start,
            next: next,
            tracked: tracked,
          )) {
        return null;
      }
    }
    return <FeaturePoint?>[
      for (int index = 0; index < count; index++)
        tracked[index] == 1
            ? (x: next[index * 2] + _half, y: next[index * 2 + 1] + _half)
            : null,
    ];
  }

  static FeaturePoint? _trackPoint(
    OpticalFlowPyramid from,
    OpticalFlowPyramid to,
    FeaturePoint point,
    _WindowBuffers buffers,
  ) {
    double nextX = 0, nextY = 0;
    bool isTracked = true;
    for (int level = maximumLevel; level >= 0; level--) {
      final double scale = 1 / (1 << level);
      final double startX = point.x * scale - _half;
      final double startY = point.y * scale - _half;
      if (level == maximumLevel) {
        nextX = startX;
        nextY = startY;
      } else {
        nextX = nextX * 2 + _half;
        nextY = nextY * 2 + _half;
      }
      final ({double x, double y, bool isTracked}) refined = _refineAtLevel(
        from.levels[level],
        to.levels[level],
        startX,
        startY,
        nextX,
        nextY,
        buffers,
      );
      nextX = refined.x;
      nextY = refined.y;
      if (level == 0) isTracked = refined.isTracked;
    }
    return isTracked ? (x: nextX + _half, y: nextY + _half) : null;
  }

  /// 한 층 반복 (창 왼쪽 위 좌표로 입출력, 실패하면 시작값 그대로·isTracked false)
  static ({double x, double y, bool isTracked}) _refineAtLevel(
    OpticalFlowLevel from,
    OpticalFlowLevel to,
    double startX,
    double startY,
    double nextX,
    double nextY,
    _WindowBuffers buffers,
  ) {
    if (_isOutside(from, startX, startY)) {
      return (x: nextX, y: nextY, isTracked: false);
    }
    // 앞 영상 창 (밝기·기울기) > 구조 행렬
    final Float32List window = buffers.window;
    final Float32List gradientX = buffers.gradientX;
    final Float32List gradientY = buffers.gradientY;
    final Float32List moved = buffers.moved;
    from.fillBrightnessWindow(startX, startY, windowSide, window);
    from.fillGradientWindows(startX, startY, windowSide, gradientX, gradientY);
    double a11 = 0, a12 = 0, a22 = 0;
    for (int index = 0; index < _area; index++) {
      a11 += gradientX[index] * gradientX[index];
      a12 += gradientX[index] * gradientY[index];
      a22 += gradientY[index] * gradientY[index];
    }
    final double determinant = a11 * a22 - a12 * a12;
    final double minimumEigenvalue =
        (a22 + a11 - math.sqrt((a11 - a22) * (a11 - a22) + 4 * a12 * a12)) /
        (2 * _area);
    if (minimumEigenvalue < minimumEigenvaluePerPixel ||
        determinant < minimumDeterminant) {
      return (x: nextX, y: nextY, isTracked: false);
    }
    // 뒤 영상 차이 > 이동 보정 반복 (진동하면 절반 되돌리고 멈춤)
    double previousStepX = 0, previousStepY = 0;
    for (int iteration = 0; iteration < maximumIterations; iteration++) {
      if (_isOutside(to, nextX, nextY)) {
        return (x: nextX, y: nextY, isTracked: false);
      }
      to.fillBrightnessWindow(nextX, nextY, windowSide, moved);
      double b1 = 0, b2 = 0;
      for (int index = 0; index < _area; index++) {
        final double difference = moved[index] - window[index];
        b1 += difference * gradientX[index];
        b2 += difference * gradientY[index];
      }
      final double stepX = (a12 * b2 - a22 * b1) / determinant;
      final double stepY = (a12 * b1 - a11 * b2) / determinant;
      nextX += stepX;
      nextY += stepY;
      if (stepX * stepX + stepY * stepY <= convergedStepSquared) break;
      if (iteration > 0 &&
          (stepX + previousStepX).abs() < 0.01 &&
          (stepY + previousStepY).abs() < 0.01) {
        nextX -= stepX * 0.5;
        nextY -= stepY * 0.5;
        break;
      }
      previousStepX = stepX;
      previousStepY = stepY;
    }
    return (x: nextX, y: nextY, isTracked: true);
  }

  /// 창 왼쪽 위가 층 밖으로 창 한 변 이상 벗어남
  static bool _isOutside(OpticalFlowLevel level, double x, double y) {
    final int left = x.floor(), top = y.floor();
    return left < -windowSide ||
        left >= level.width ||
        top < -windowSide ||
        top >= level.height;
  }
}

/// 점 하나 추적에 다시 쓰는 창 버퍼: 앞 영상 밝기·기울기, 뒤 영상 밝기
class _WindowBuffers {
  final Float32List window = Float32List(PyramidLucasKanade._area);
  final Float32List gradientX = Float32List(PyramidLucasKanade._area);
  final Float32List gradientY = Float32List(PyramidLucasKanade._area);
  final Float32List moved = Float32List(PyramidLucasKanade._area);
}
