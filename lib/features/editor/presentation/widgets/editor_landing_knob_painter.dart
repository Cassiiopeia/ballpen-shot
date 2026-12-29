import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 착지 손잡이 그림: 선 잔상(안내) > 땅 고리·착지 점 > 줄기 > 무광 검정 손잡이 > 옮긴 뒤 확인 표시
class EditorLandingKnobPainter extends CustomPainter {
  const EditorLandingKnobPainter({
    required this.point,
    required this.knob,
    required this.ghost,
    required this.guidePhase,
    required this.press,
    required this.done,
    this.diameter = BsSizes.landingKnobDiameter,
  });

  // 손잡이 지름 (좁은 영상에서는 작게)
  final double diameter;
  // 착지점·손잡이 중심 (뷰포트 좌표)
  final Offset point;
  final Offset knob;
  // 안내 중 착지점 쪽이 살짝 옮겨 간 선 표본 (안내 아니면 비어 있음)
  final List<Offset> ghost;
  // 안내 반복 위상 0..1 (null: 안내 아님 또는 동작 줄이기)
  final double? guidePhase;
  // 0 놓임, 1 누름
  final double press;
  // 확인 표시 진행 0..1 (null: 없음)
  final double? done;

  static const double _ringFlatness = 0.38;
  static const double _ghostDash = 2;
  static const double _ghostGap = 8;
  static const double _shadowBlur = 8;
  static const double _shadowDrop = 6;
  static const double _chevronOffset = 11;
  static const double _chevronSize = 4.5;
  static const double _doneRadius = 13;

  Paint _stroke(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width
    ..color = color;

  @override
  void paint(Canvas canvas, Size size) {
    _paintGhost(canvas);
    _paintRings(canvas);
    _paintStem(canvas);
    _paintKnob(canvas);
    _paintPoint(canvas);
  }

  /// 선이 갔다 돌아오는 점선 잔상
  void _paintGhost(Canvas canvas) {
    if (ghost.length < 2) return;
    final Path path = Path()..moveTo(ghost.first.dx, ghost.first.dy);
    for (final Offset sample in ghost.skip(1)) {
      path.lineTo(sample.dx, sample.dy);
    }
    final Path dashed = Path();
    for (final metric in path.computeMetrics()) {
      for (double at = 0; at < metric.length; at += _ghostDash + _ghostGap) {
        dashed.addPath(metric.extractPath(at, at + _ghostDash), Offset.zero);
      }
    }
    canvas.drawPath(dashed, _stroke(BsColors.handleOutline, 4.5));
    canvas.drawPath(dashed, _stroke(BsColors.selectionRing, 2.5));
  }

  void _paintRing(Canvas canvas, double radius, double opacity) {
    final Rect rect = Rect.fromCenter(
      center: point,
      width: radius * 2,
      height: radius * 2 * _ringFlatness,
    );
    canvas.drawOval(
      rect,
      _stroke(BsColors.handleOutline.withValues(alpha: opacity * 0.5), 3.5),
    );
    canvas.drawOval(
      rect,
      _stroke(BsColors.selectionRing.withValues(alpha: opacity), 1.5),
    );
  }

  /// 땅 고리: 평소 하나, 안내 중에는 퍼지는 두 겹
  void _paintRings(Canvas canvas) {
    final double? phase = guidePhase;
    if (phase == null) {
      _paintRing(canvas, BsSizes.landingRingRadius * (1 + 0.6 * press), 0.9);
      return;
    }
    for (final double shift in const <double>[0, 0.5]) {
      final double progress = (phase * 2 + shift) % 1;
      _paintRing(
        canvas,
        BsSizes.landingRingRadius * (0.8 + 2 * progress),
        1 - progress,
      );
    }
  }

  void _paintStem(Canvas canvas) {
    final Offset toKnob = knob - point;
    if (toKnob.distance <= diameter / 2) return;
    final Offset end = knob - toKnob / toKnob.distance * (diameter / 2);
    canvas.drawLine(point, end, _stroke(BsColors.handleOutline, 4.5));
    canvas.drawLine(point, end, _stroke(BsColors.selectionRing, 1.5));
  }

  void _paintKnob(Canvas canvas) {
    final double radius =
        diameter / 2 * (1 - (1 - BsMotion.pressedScale) * press);
    // 누르면 바닥에 가까워져 그림자가 줄어듦
    canvas.drawCircle(
      knob + Offset(0, _shadowDrop * (1 - 0.7 * press)),
      radius,
      Paint()
        ..color = BsColors.knobShadow
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          _shadowBlur * (1 - 0.5 * press),
        ),
    );
    final Rect body = Rect.fromCircle(center: knob, radius: radius);
    canvas.drawCircle(
      knob,
      radius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.6),
          radius: 1.1,
          colors: <Color>[BsColors.knobTop, BsColors.knobBottom],
        ).createShader(body),
    );
    // 윗변만 밝은 테두리 (금속 반사광)
    canvas.drawCircle(
      knob,
      radius - 0.75,
      _stroke(BsColors.knobRimLight, 1.5)
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[BsColors.knobRimLight, BsColors.knobRimDark],
        ).createShader(body),
    );
    _paintChevrons(canvas);
  }

  /// 네 방향 갈매기표와 가운데 점 (어느 쪽으로든 끌 수 있음)
  void _paintChevrons(Canvas canvas) {
    final Paint paint = _stroke(BsColors.textPrimary, 2);
    for (int quarter = 0; quarter < 4; quarter++) {
      final double angle = quarter * math.pi / 2;
      canvas
        ..save()
        ..translate(knob.dx, knob.dy)
        ..rotate(angle)
        ..scale(diameter / BsSizes.landingKnobDiameter)
        ..drawPath(
          Path()
            ..moveTo(-_chevronSize, -_chevronOffset)
            ..lineTo(0, -_chevronOffset - _chevronSize)
            ..lineTo(_chevronSize, -_chevronOffset),
          paint,
        )
        ..restore();
    }
    canvas.drawCircle(knob, 2.5, Paint()..color = BsColors.textPrimary);
  }

  /// 착지 점, 옮긴 직후에는 확인 표시
  void _paintPoint(Canvas canvas) {
    final double? progress = done;
    if (progress == null) {
      canvas.drawCircle(point, 8.5, Paint()..color = BsColors.handleOutline);
      canvas.drawCircle(point, 6, Paint()..color = BsColors.selectionRing);
      return;
    }
    canvas.drawCircle(point, _doneRadius, Paint()..color = BsColors.knobBottom);
    canvas.drawCircle(point, _doneRadius, _stroke(BsColors.selectionRing, 1.5));
    final Path check = Path()
      ..moveTo(point.dx - 6, point.dy)
      ..lineTo(point.dx - 2, point.dy + 4)
      ..lineTo(point.dx + 6, point.dy - 4);
    final double drawn = math.min(1, progress * 3);
    for (final metric in check.computeMetrics()) {
      canvas.drawPath(
        metric.extractPath(0, metric.length * drawn),
        _stroke(BsColors.selectionRing, 2.4),
      );
    }
  }

  @override
  bool shouldRepaint(EditorLandingKnobPainter oldDelegate) =>
      oldDelegate.point != point ||
      oldDelegate.knob != knob ||
      oldDelegate.guidePhase != guidePhase ||
      oldDelegate.press != press ||
      oldDelegate.done != done ||
      oldDelegate.diameter != diameter ||
      !identical(oldDelegate.ghost, ghost);
}
