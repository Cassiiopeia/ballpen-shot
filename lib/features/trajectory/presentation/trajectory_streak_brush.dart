import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 속도 잔상 붓: 머리에서 경로를 거슬러 주어진 길이만큼 밝은 선을 그림
/// 색 번짐(굵게) > 흰 심지(가늘게) 2겹, 머리에서 멀어질수록 빠르게 투명
class TrajectoryStreakBrush {
  // 그리지 않는 최소 길이 (논리 픽셀)
  static const double _minimumLengthPixels = 1;

  // 색 번짐: 굵기 배율(머리 굵기 대비), 머리 쪽 불투명도, 섞는 흰색 비율
  static const double _hazeWidthFactor = 1.7;
  static const double _hazeOpacity = 0.5;
  static const double _hazeWhiteMixRatio = 0.45;

  // 흰 심지: 굵기 배율(머리 굵기 대비), 머리 쪽 불투명도
  static const double _coreWidthFactor = 0.62;
  static const double _coreOpacity = 0.95;

  // 불투명도 곡선: 중간 지점 위치(길이 대비)와 그 지점의 남은 비율
  static const double _fadeMiddleStop = 0.4;
  static const double _fadeMiddleRemainRatio = 0.3;
  static const List<double> _fadeStops = <double>[0, _fadeMiddleStop, 1];

  static const Color _white = Color.from(alpha: 1, red: 1, green: 1, blue: 1);

  final Path _streakPath = Path();
  final Paint _streakPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// 머리 뒤 lengthPixels 구간 그리기. headWidthPixels는 머리 위치 선 굵기
  void draw(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    required double lengthPixels,
    required double headWidthPixels,
    required Color color,
  }) {
    final head = visiblePath.head;
    final streakTail = _traceBackFromHead(visiblePath, lengthPixels);
    if ((streakTail - head).distance < _minimumLengthPixels) {
      return;
    }
    _strokeFading(
      canvas,
      head,
      streakTail,
      color: Color.lerp(color, _white, _hazeWhiteMixRatio)!,
      opacity: _hazeOpacity,
      widthPixels: headWidthPixels * _hazeWidthFactor,
    );
    _strokeFading(
      canvas,
      head,
      streakTail,
      color: _white,
      opacity: _coreOpacity,
      widthPixels: headWidthPixels * _coreWidthFactor,
    );
  }

  /// 머리에서 경로를 거슬러 lengthPixels만큼 Path 구성 > 잔상 끝 위치
  Offset _traceBackFromHead(
    TrajectoryVisiblePath visiblePath,
    double lengthPixels,
  ) {
    final points = visiblePath.points;
    var streakTail = points.last;
    var remainingPixels = lengthPixels;
    _streakPath
      ..reset()
      ..moveTo(streakTail.dx, streakTail.dy);
    for (
      var pointIndex = points.length - 1;
      pointIndex > 0 && remainingPixels > 0;
      pointIndex--
    ) {
      final segmentStart = points[pointIndex];
      final segmentEnd = points[pointIndex - 1];
      final segmentLengthPixels = (segmentEnd - segmentStart).distance;
      streakTail = segmentLengthPixels > remainingPixels
          ? Offset.lerp(
              segmentStart,
              segmentEnd,
              remainingPixels / segmentLengthPixels,
            )!
          : segmentEnd;
      remainingPixels -= segmentLengthPixels;
      _streakPath.lineTo(streakTail.dx, streakTail.dy);
    }
    return streakTail;
  }

  /// 머리 > 잔상 끝 방향으로 투명해지는 선 한 겹
  void _strokeFading(
    Canvas canvas,
    Offset head,
    Offset streakTail, {
    required Color color,
    required double opacity,
    required double widthPixels,
  }) {
    _streakPaint
      ..strokeWidth = widthPixels
      ..shader = Gradient.linear(head, streakTail, <Color>[
        color.withValues(alpha: opacity),
        color.withValues(alpha: opacity * _fadeMiddleRemainRatio),
        color.withValues(alpha: 0),
      ], _fadeStops);
    canvas.drawPath(_streakPath, _streakPaint);
  }
}
