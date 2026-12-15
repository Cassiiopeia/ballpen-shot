import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/intro/domain/intro_flight_path.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_scene_colors.dart';

/// 저녁 장면 배경: 하늘·별·해 번짐 > 언덕 3겹 > 그린과 깃발 > 안개 2겹
/// 카메라가 공을 따라가면 먼 층일수록 덜 움직임, 그리기마다 새 객체는 크기별 한 번만 만듦
class IntroScenePainter extends CustomPainter {
  IntroScenePainter({required this.timeline}) : super(repaint: timeline);

  // 시간선 0..1: 카메라는 날아감 진행률(0 정지 > 1 공이 그린에 닿음)만큼 따라감
  final Animation<double> timeline;

  // 지평선 높이 비율
  static const double _horizonRatio = 0.62;
  // 층별 움직임 폭 (장면 폭 비율): 먼 언덕, 가운데 언덕, 가까운 언덕
  static const List<double> _hillShiftRatios = <double>[0.02, 0.05, 0.09];
  // 별 위치 (장면 비율)
  static const List<Offset> _starPositions = <Offset>[
    Offset(0.08, 0.1),
    Offset(0.2, 0.2),
    Offset(0.33, 0.07),
    Offset(0.45, 0.17),
    Offset(0.58, 0.06),
    Offset(0.7, 0.15),
    Offset(0.82, 0.09),
    Offset(0.92, 0.22),
    Offset(0.14, 0.32),
    Offset(0.62, 0.3),
  ];

  Size? _cachedSize;
  late Paint _skyPaint;
  late Paint _sunGlowPaint;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _prepareShaders(size);
    final double horizonY = size.height * _horizonRatio;
    final double follow = IntroFlightPath.flightProgressAt(timeline.value);
    canvas.drawRect(Offset.zero & size, _skyPaint);
    _drawStars(canvas, size);
    canvas.drawRect(Offset.zero & size, _sunGlowPaint);
    _drawHill(
      canvas,
      size,
      baseY: horizonY - size.height * 0.05,
      amplitude: size.height * 0.05,
      phase: 0.4,
      color: BsSceneColors.hillFar,
      shiftPixels: -follow * size.width * _hillShiftRatios[0],
    );
    _drawHill(
      canvas,
      size,
      baseY: horizonY,
      amplitude: size.height * 0.035,
      phase: 2.1,
      color: BsSceneColors.hillMiddle,
      shiftPixels: -follow * size.width * _hillShiftRatios[1],
    );
    _drawGreenAndFlag(canvas, size, follow);
    _drawHill(
      canvas,
      size,
      baseY: horizonY + size.height * 0.2,
      amplitude: size.height * 0.04,
      phase: 4.0,
      color: BsSceneColors.hillNear,
      shiftPixels: -follow * size.width * _hillShiftRatios[2],
    );
    _drawMist(canvas, size, follow);
  }

  void _prepareShaders(Size size) {
    if (_cachedSize == size) return;
    _cachedSize = size;
    final double horizonY = size.height * _horizonRatio;
    _skyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const <Color>[BsSceneColors.skyTop, BsSceneColors.skyHorizon],
      ).createShader(Rect.fromLTWH(0, 0, size.width, horizonY));
    _sunGlowPaint = Paint()
      ..shader =
          RadialGradient(
            colors: const <Color>[
              BsSceneColors.sunGlow,
              BsSceneColors.sunGlowClear,
            ],
          ).createShader(
            Rect.fromCircle(
              center: Offset(size.width * 0.82, horizonY),
              radius: size.width * 0.5,
            ),
          );
  }

  void _drawStars(Canvas canvas, Size size) {
    final Paint starPaint = Paint()..color = BsSceneColors.star;
    final double radius = math.max(0.8, size.width * 0.0025);
    for (final Offset position in _starPositions) {
      canvas.drawCircle(
        Offset(position.dx * size.width, position.dy * size.height),
        radius,
        starPaint,
      );
    }
  }

  /// 물결 모양 언덕: 가로로 두 번 굽이치는 윗선 아래를 채움
  void _drawHill(
    Canvas canvas,
    Size size, {
    required double baseY,
    required double amplitude,
    required double phase,
    required Color color,
    required double shiftPixels,
  }) {
    final Path hillPath = Path()..moveTo(0, size.height);
    const int segmentCount = 24;
    for (int index = 0; index <= segmentCount; index++) {
      final double ratio = index / segmentCount;
      final double x = ratio * size.width;
      final double wave = math.sin(
        (ratio * 2 * math.pi * 1.3) + phase + shiftPixels / size.width * 6,
      );
      hillPath.lineTo(x, baseY + wave * amplitude);
    }
    hillPath
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(hillPath, Paint()..color = color);
  }

  void _drawGreenAndFlag(Canvas canvas, Size size, double follow) {
    final Offset center = Offset(
      IntroFlightPath.landingPosition.dx * size.width -
          follow * size.width * 0.02,
      IntroFlightPath.landingPosition.dy * size.height,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: center,
        width: size.width * 0.26,
        height: size.height * 0.04,
      ),
      Paint()..color = BsSceneColors.green,
    );
    final Offset poleBottom = center.translate(size.width * 0.03, 0);
    final Offset poleTop = poleBottom.translate(0, -size.height * 0.12);
    canvas.drawLine(
      poleBottom,
      poleTop,
      Paint()
        ..color = BsSceneColors.flagPole
        ..strokeWidth = math.max(1.5, size.width * 0.004),
    );
    canvas.drawPath(
      Path()
        ..moveTo(poleTop.dx, poleTop.dy)
        ..lineTo(
          poleTop.dx + size.width * 0.05,
          poleTop.dy + size.height * 0.02,
        )
        ..lineTo(poleTop.dx, poleTop.dy + size.height * 0.04)
        ..close(),
      Paint()..color = BsSceneColors.flagCloth,
    );
  }

  void _drawMist(Canvas canvas, Size size, double follow) {
    final Paint mistPaint = Paint()..color = BsSceneColors.mist;
    final double horizonY = size.height * _horizonRatio;
    for (int layer = 0; layer < 2; layer++) {
      final double drift = (follow * 0.1 + layer * 0.45) * size.width;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(
            (size.width * (0.3 + layer * 0.4) - drift) % (size.width * 1.4),
            horizonY + size.height * (0.03 + layer * 0.06),
          ),
          width: size.width * 0.7,
          height: size.height * 0.08,
        ),
        mistPaint,
      );
    }
  }

  @override
  bool shouldRepaint(IntroScenePainter oldDelegate) =>
      oldDelegate.timeline != timeline;
}
