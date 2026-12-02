import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/point_handle_geometry.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 안내선 경로 보관: 곡선·크기가 같으면 같은 Path 재사용
class TrajectoryGuidePathCache {
  TrajectoryCurve? _curve;
  Size? _size;
  Path _path = Path();

  /// 곡선 표본 전체 > 캔버스 좌표 Path
  Path resolve(TrajectoryCurve curve, Size size) {
    if (identical(curve, _curve) && size == _size) return _path;
    final Path path = Path();
    for (int index = 0; index < curve.samples.length; index++) {
      final Offset position = PointHandleGeometry.toCanvasPosition(
        curve.samples[index],
        size,
      );
      if (index == 0) {
        path.moveTo(position.dx, position.dy);
      } else {
        path.lineTo(position.dx, position.dy);
      }
    }
    _curve = curve;
    _size = size;
    return _path = path;
  }
}

/// 편집 안내선 그림: 곡선 전체를 얇은 반투명 선으로 (어두운 외곽선 위에 밝은 선)
/// 굵기는 배율로 나눠 화면상 일정
class EditorTrajectoryGuidePainter extends CustomPainter {
  EditorTrajectoryGuidePainter({
    required this.curve,
    required this.pathCache,
    required this.canvasZoom,
  }) : super(repaint: canvasZoom);

  static final Paint _outlinePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = BsColors.handleOutline;
  static final Paint _linePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = BsColors.guideLine;

  final TrajectoryCurve curve;
  final TrajectoryGuidePathCache pathCache;
  final ValueListenable<CanvasZoom> canvasZoom;

  @override
  void paint(Canvas canvas, Size size) {
    // 점 1개는 이을 선이 없음
    if (curve.samples.length < 2) return;
    final double screenUnit = 1 / canvasZoom.value.scale;
    final Path path = pathCache.resolve(curve, size);
    _outlinePaint.strokeWidth =
        (BsSizes.guideLineWidth + BsSizes.handleOutlineWidth * 2) * screenUnit;
    _linePaint.strokeWidth = BsSizes.guideLineWidth * screenUnit;
    canvas.drawPath(path, _outlinePaint);
    canvas.drawPath(path, _linePaint);
  }

  @override
  bool shouldRepaint(EditorTrajectoryGuidePainter oldDelegate) {
    return !identical(oldDelegate.curve, curve);
  }
}
