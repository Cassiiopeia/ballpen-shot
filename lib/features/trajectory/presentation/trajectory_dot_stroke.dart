import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 점선 붓: 출발점부터의 경로 길이 기준 같은 간격 점 > 꼬리가 움직여도 점 자리 고정, 머리에는 항상 점
/// 점 지름은 그 자리 선 굵기(원근·선 끝 반영), 색은 그 자리 스타일 색
class TrajectoryDotStroke {
  final Paint _dotPaint = Paint();

  /// 보이는 구간에 점 찍기 (spacingPixels: 점 간격, widthAt·colorAt: 소수 표본 인덱스 > 굵기·색)
  void draw(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    required double spacingPixels,
    required double Function(double sampleIndex) widthAt,
    required Color Function(double sampleIndex) colorAt,
  }) {
    final double tailIndex = visiblePath.sampleIndexes.first;
    final double headIndex = visiblePath.sampleIndexes.last;
    if (spacingPixels > 0) {
      final double tailLength = visiblePath.lengthPixelsAt(tailIndex);
      final double headLength = visiblePath.lengthPixelsAt(headIndex);
      for (
        var dotLength = (tailLength / spacingPixels).ceil() * spacingPixels;
        dotLength < headLength;
        dotLength += spacingPixels
      ) {
        _drawDot(
          canvas,
          visiblePath,
          _sampleIndexAtLength(visiblePath, dotLength),
          widthAt,
          colorAt,
        );
      }
    }
    _drawDot(canvas, visiblePath, headIndex, widthAt, colorAt);
  }

  void _drawDot(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    double sampleIndex,
    double Function(double sampleIndex) widthAt,
    Color Function(double sampleIndex) colorAt,
  ) {
    _dotPaint.color = colorAt(sampleIndex);
    canvas.drawCircle(
      visiblePath.pointAtSampleIndex(sampleIndex),
      widthAt(sampleIndex) / 2,
      _dotPaint,
    );
  }

  /// 경로 길이 > 소수 표본 인덱스 (누적 길이 이진 탐색 > 구간 안 선형 보간)
  static double _sampleIndexAtLength(
    TrajectoryVisiblePath visiblePath,
    double lengthPixels,
  ) {
    final List<double> lengths = visiblePath.cumulativeLengthsPixels;
    var lowerIndex = 0;
    var upperIndex = lengths.length - 1;
    while (upperIndex - lowerIndex > 1) {
      final int middleIndex = (lowerIndex + upperIndex) ~/ 2;
      if (lengths[middleIndex] <= lengthPixels) {
        lowerIndex = middleIndex;
      } else {
        upperIndex = middleIndex;
      }
    }
    final double spanLength = lengths[upperIndex] - lengths[lowerIndex];
    if (spanLength <= 0) return lowerIndex.toDouble();
    return lowerIndex + (lengthPixels - lengths[lowerIndex]) / spanLength;
  }
}
