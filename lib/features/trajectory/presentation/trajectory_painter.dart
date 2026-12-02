import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_stroke_renderer.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 궤적 그리기: 현재 영상 시각 > 보이는 구간과 불투명도 > 선 그리기
/// 시각 변화는 repaint로 다시 그림, curve와 size가 같으면 화면 좌표 재사용
class TrajectoryPainter extends CustomPainter {
  TrajectoryPainter({
    required this.curve,
    required this.style,
    required this.readPosition,
    required this.isFullPathVisible,
    required Listenable repaint,
  }) : _referenceWidthPixels = _videoReferenceWidthPixels,
       _strokeRenderer = TrajectoryStrokeRenderer(style),
       super(repaint: repaint);

  /// 정적 미리보기: 고정 포물선, 꼬리가 있는 스타일은 꼬리가 보이는 시각에 고정
  TrajectoryPainter.preview({required this.style})
    : curve = _previewCurve,
      readPosition = _readPreviewPosition,
      isFullPathVisible = style.tail == TrajectoryTail.full,
      _referenceWidthPixels = _previewReferenceWidthPixels,
      _strokeRenderer = TrajectoryStrokeRenderer(style);

  /// 보관함 칸 그림: 찍은 궤적 전체를 정적으로 한 번 그림
  TrajectoryPainter.thumbnail({required this.curve, required this.style})
    : readPosition = _readThumbnailPosition,
      isFullPathVisible = true,
      _referenceWidthPixels = _previewReferenceWidthPixels,
      _strokeRenderer = TrajectoryStrokeRenderer(style);

  // thickness 기준 폭 (논리 픽셀): 영상 위, 작은 미리보기
  static const double _videoReferenceWidthPixels = 390;
  static const double _previewReferenceWidthPixels = 130;

  // 꼬리 길이 (진행률 기준)
  static const double _longTailProgressLength = 0.45;
  static const double _shortTailProgressLength = 0.18;

  // 마지막 점 이후 사라지는 시간
  static const Duration _fadeOutDuration = Duration(milliseconds: 800);

  // 미리보기에서 꼬리 스타일의 머리 위치 (진행률)
  static const double _previewTailHeadProgress = 0.8;

  // 미리보기 포물선: 왼쪽 아래 > 꼭대기 > 오른쪽 아래 (정규화 좌표, 같은 시간 간격)
  static const Duration _previewSpanDuration = Duration(milliseconds: 250);
  static const List<Offset> _previewPositions = <Offset>[
    Offset(0.12, 0.82),
    Offset(0.33, 0.41),
    Offset(0.525, 0.26),
    Offset(0.71, 0.36),
    Offset(0.88, 0.72),
  ];

  static final TrajectoryCurve _previewCurve =
      TrajectoryCurve.fromPoints(<TrajectoryPoint>[
        for (var index = 0; index < _previewPositions.length; index++)
          TrajectoryPoint(
            time: _previewSpanDuration * index,
            position: _previewPositions[index],
          ),
      ]);

  final TrajectoryCurve curve;
  final TrajectoryStyle style;

  // 매 프레임 현재 영상 시각
  final Duration Function() readPosition;
  final bool isFullPathVisible;

  final double _referenceWidthPixels;
  final TrajectoryStrokeRenderer _strokeRenderer;
  final TrajectoryVisiblePath _visiblePath = TrajectoryVisiblePath();

  static Duration _readThumbnailPosition() => Duration.zero;

  static Duration _readPreviewPosition() =>
      _previewCurve.endTime * _previewTailHeadProgress;

  @override
  void paint(Canvas canvas, Size size) {
    if (curve.isEmpty || size.isEmpty) {
      return;
    }
    var startProgress = 0.0;
    var endProgress = 1.0;
    var opacity = 1.0;
    if (!isFullPathVisible) {
      final time = readPosition();
      if (time < curve.startTime) {
        return;
      }
      opacity = _fadeOpacityAt(time);
      if (opacity <= 0) {
        return;
      }
      endProgress = curve.progressAt(time);
      startProgress = _tailStartProgress(endProgress);
    }

    _visiblePath.update(
      curve: curve,
      size: size,
      startProgress: startProgress,
      endProgress: endProgress,
    );
    _strokeRenderer.draw(
      canvas,
      _visiblePath,
      strokeWidthPixels: style.thickness * size.width / _referenceWidthPixels,
      opacity: opacity,
    );
  }

  /// 머리 진행률 > 꼬리 끝 진행률
  double _tailStartProgress(double headProgress) {
    final tailProgressLength = switch (style.tail) {
      TrajectoryTail.full => 1.0,
      TrajectoryTail.long => _longTailProgressLength,
      TrajectoryTail.short => _shortTailProgressLength,
    };
    return math.max(0.0, headProgress - tailProgressLength);
  }

  /// 페이드 아웃: endTime 이후 800ms 동안 1 > 0, 꺼져 있으면 항상 1
  double _fadeOpacityAt(Duration time) {
    if (!style.isFadeOutEnabled || time <= curve.endTime) {
      return 1;
    }
    final elapsedRatio =
        (time - curve.endTime).inMicroseconds / _fadeOutDuration.inMicroseconds;
    return (1 - elapsedRatio).clamp(0.0, 1.0);
  }

  @override
  bool shouldRepaint(TrajectoryPainter oldDelegate) =>
      !identical(oldDelegate.curve, curve) ||
      oldDelegate.style != style ||
      oldDelegate.isFullPathVisible != isFullPathVisible;
}
