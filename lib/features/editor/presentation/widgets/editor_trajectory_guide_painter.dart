import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/point_handle_geometry.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 안내선 경로 보관: 표본 목록(같은 객체)·크기가 같으면 같은 Path 재사용
class TrajectoryGuidePathCache {
  List<Offset>? _samples;
  Size? _size;
  Path _path = Path();

  /// 정규화 표본 전체 > 캔버스 좌표 Path
  Path resolve(List<Offset> samples, Size size) {
    if (identical(samples, _samples) && size == _size) return _path;
    final Path path = Path();
    for (int index = 0; index < samples.length; index++) {
      final Offset position = PointHandleGeometry.toCanvasPosition(
        samples[index],
        size,
      );
      if (index == 0) {
        path.moveTo(position.dx, position.dy);
      } else {
        path.lineTo(position.dx, position.dy);
      }
    }
    _samples = samples;
    _size = size;
    return _path = path;
  }
}

/// 편집 안내선 그림: 곡선 전체를 얇은 반투명 선으로 (어두운 외곽선 위에 밝은 선)
/// 굵기는 배율로 나눠 화면상 일정
class EditorTrajectoryGuidePainter extends CustomPainter {
  EditorTrajectoryGuidePainter({
    required this.samples,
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

  // 그릴 프레임의 정규화 곡선 표본
  final List<Offset> samples;
  final TrajectoryGuidePathCache pathCache;
  final ValueListenable<CanvasZoom> canvasZoom;

  @override
  void paint(Canvas canvas, Size size) {
    // 점 1개는 이을 선이 없음
    if (samples.length < 2) return;
    final double screenUnit = 1 / canvasZoom.value.scale;
    final Path path = pathCache.resolve(samples, size);
    _outlinePaint.strokeWidth =
        (BsSizes.guideLineWidth + BsSizes.handleOutlineWidth * 2) * screenUnit;
    _linePaint.strokeWidth = BsSizes.guideLineWidth * screenUnit;
    canvas.drawPath(path, _outlinePaint);
    canvas.drawPath(path, _linePaint);
  }

  @override
  bool shouldRepaint(EditorTrajectoryGuidePainter oldDelegate) {
    return !identical(oldDelegate.samples, samples);
  }
}
