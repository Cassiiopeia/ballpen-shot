import 'dart:math' as math;
import 'dart:typed_data';

import 'gray_frame.dart';

/// 화면 위 점 (화소 좌표)
typedef FeaturePoint = ({double x, double y});

/// 추적용 코너 찾기 (원본: OpenCV goodFeaturesToTrack, 최소 고유값·3x3 블록)
/// 고유값 지도 > 최댓값 비율 미만 제거 > 3x3 극대 > 강한 순 정렬 > 최소 거리 안 약한 코너 제거
abstract final class CornerFeatureDetector {
  // 최대 코너 수, 최댓값 대비 최소 세기, 코너 사이 최소 거리 (px) (flightlib 값)
  static const int maximumCornerCount = 600;
  static const double qualityLevel = 0.01;
  static const double minimumDistancePixels = 6;

  static List<FeaturePoint> detect(GrayFrame frame) {
    final Float32List strength = _minimumEigenvalues(frame);
    final List<int> candidates = _localMaxima(
      strength,
      frame.width,
      frame.height,
    );
    // 강한 순, 같으면 뒤 화소 먼저 (OpenCV 정렬과 같은 순서)
    candidates.sort((int a, int b) {
      final int byStrength = strength[b].compareTo(strength[a]);
      return byStrength != 0 ? byStrength : b.compareTo(a);
    });
    return _spreadOut(candidates, frame.width);
  }

  /// 소벨 기울기 > 3x3 합 공분산 > 화소별 최소 고유값 (가장자리는 반사)
  static Float32List _minimumEigenvalues(GrayFrame frame) {
    final int width = frame.width, height = frame.height;
    final Float32List xx = Float32List(width * height);
    final Float32List xy = Float32List(width * height);
    final Float32List yy = Float32List(width * height);
    for (int row = 0; row < height; row++) {
      final int up = _reflect(row - 1, height) * width;
      final int middle = row * width;
      final int down = _reflect(row + 1, height) * width;
      for (int column = 0; column < width; column++) {
        final int left = _reflect(column - 1, width);
        final int right = _reflect(column + 1, width);
        final Uint8List p = frame.pixels;
        final double dx =
            (p[up + right] - p[up + left]) +
            2.0 * (p[middle + right] - p[middle + left]) +
            (p[down + right] - p[down + left]);
        final double dy =
            (p[down + left] - p[up + left]) +
            2.0 * (p[down + column] - p[up + column]) +
            (p[down + right] - p[up + right]);
        xx[middle + column] = dx * dx;
        xy[middle + column] = dx * dy;
        yy[middle + column] = dy * dy;
      }
    }
    final Float32List sumXx = _boxSum(xx, width, height);
    final Float32List sumXy = _boxSum(xy, width, height);
    final Float32List sumYy = _boxSum(yy, width, height);
    final Float32List eigenvalues = Float32List(width * height);
    for (int index = 0; index < eigenvalues.length; index++) {
      final double a = sumXx[index] * 0.5, b = sumXy[index];
      final double c = sumYy[index] * 0.5;
      eigenvalues[index] = (a + c) - math.sqrt((a - c) * (a - c) + b * b);
    }
    return eigenvalues;
  }

  /// 3x3 합 (가장자리 반사)
  static Float32List _boxSum(Float32List source, int width, int height) {
    final Float32List summed = Float32List(width * height);
    for (int row = 0; row < height; row++) {
      for (int column = 0; column < width; column++) {
        double total = 0;
        for (int dy = -1; dy <= 1; dy++) {
          final int line = _reflect(row + dy, height) * width;
          for (int dx = -1; dx <= 1; dx++) {
            total += source[line + _reflect(column + dx, width)];
          }
        }
        summed[row * width + column] = total;
      }
    }
    return summed;
  }

  /// 최댓값 비율 이상이면서 3x3 이웃 중 가장 큰 화소 (바깥 1줄 제외)
  static List<int> _localMaxima(Float32List strength, int width, int height) {
    double strongest = 0;
    for (final double cornerStrength in strength) {
      strongest = math.max(strongest, cornerStrength);
    }
    final double floor = strongest * qualityLevel;
    final List<int> maxima = <int>[];
    for (int row = 1; row < height - 1; row++) {
      for (int column = 1; column < width - 1; column++) {
        final int index = row * width + column;
        final double cornerStrength = strength[index];
        if (cornerStrength <= 0 || cornerStrength < floor) continue;
        if (_isNeighborhoodMaximum(strength, index, width, cornerStrength)) {
          maxima.add(index);
        }
      }
    }
    return maxima;
  }

  static bool _isNeighborhoodMaximum(
    Float32List strength,
    int index,
    int width,
    double cornerStrength,
  ) {
    for (int dy = -1; dy <= 1; dy++) {
      for (int dx = -1; dx <= 1; dx++) {
        if (strength[index + dy * width + dx] > cornerStrength) return false;
      }
    }
    return true;
  }

  /// 강한 순으로 고르며 이미 고른 코너와 최소 거리 안이면 버림 (격자 칸으로 이웃만 확인)
  static List<FeaturePoint> _spreadOut(List<int> sortedIndices, int width) {
    const double distance = minimumDistancePixels;
    final Map<int, List<FeaturePoint>> chosenByCell =
        <int, List<FeaturePoint>>{};
    final List<FeaturePoint> chosen = <FeaturePoint>[];
    for (final int index in sortedIndices) {
      final double x = (index % width).toDouble(),
          y = (index ~/ width).toDouble();
      final int cellX = x ~/ distance, cellY = y ~/ distance;
      if (_hasChosenNearby(chosenByCell, cellX, cellY, x, y)) continue;
      final FeaturePoint point = (x: x, y: y);
      chosen.add(point);
      chosenByCell
          .putIfAbsent(cellY * 100000 + cellX, () => <FeaturePoint>[])
          .add(point);
      if (chosen.length == maximumCornerCount) break;
    }
    return chosen;
  }

  static bool _hasChosenNearby(
    Map<int, List<FeaturePoint>> chosenByCell,
    int cellX,
    int cellY,
    double x,
    double y,
  ) {
    const double limit = minimumDistancePixels * minimumDistancePixels;
    for (int row = cellY - 1; row <= cellY + 1; row++) {
      for (int column = cellX - 1; column <= cellX + 1; column++) {
        for (final FeaturePoint other
            in chosenByCell[row * 100000 + column] ?? const <FeaturePoint>[]) {
          final double dx = other.x - x, dy = other.y - y;
          if (dx * dx + dy * dy < limit) return true;
        }
      }
    }
    return false;
  }

  /// 범위 밖 좌표 > 가장자리 기준 반사 (-1 > 1, size > size-2)
  static int _reflect(int position, int size) {
    if (size == 1) return 0;
    if (position < 0) return -position;
    if (position >= size) return 2 * size - position - 2;
    return position;
  }
}
