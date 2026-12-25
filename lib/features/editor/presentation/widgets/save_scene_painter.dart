import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_scene_colors.dart';

/// 저장 장면: 타석 뒤에서 본 해 진 코스, 진행률만큼 선이 날아가 깃발에 착지
/// 설계 좌표(designWidth x designHeight)를 폭에 맞춰 늘리고 남는 위쪽은 하늘
class SaveScenePainter extends CustomPainter {
  const SaveScenePainter({
    required this.flight,
    required this.landing,
    required this.lineColor,
    this.isFlightShown = true,
  });

  // 0..1 비행 진행 (실제 내보내기 진행률)
  final double flight;
  // 0..1 착지 뒤 물결
  final double landing;
  final Color lineColor;
  // 실패·취소: 선과 공을 빼고 코스만
  final bool isFlightShown;

  static const double designWidth = 340;
  static const double designHeight = 300;
  static const double _horizon = 190;
  static const Offset _tee = Offset(52, 282);
  static const Offset _apexStart = Offset(70, 40);
  static const Offset _apexEnd = Offset(230, -18);
  static const Offset _flag = Offset(214, 196);
  static const int _flightSegments = 60;

  @override
  void paint(Canvas canvas, Size size) {
    final double scale = size.width / designWidth;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(0, size.height - designHeight * scale)
      ..scale(scale);
    _paintSky(canvas, size.height / scale);
    _paintGround(canvas);
    _paintFlag(canvas);
    if (isFlightShown) _paintFlight(canvas);
    canvas.restore();
  }

  void _paintSky(Canvas canvas, double visibleHeight) {
    final Rect sky = Rect.fromLTRB(
      0,
      designHeight - visibleHeight,
      designWidth,
      _horizon,
    );
    canvas.drawRect(
      sky,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[BsSceneColors.skyTop, BsSceneColors.skyHorizon],
        ).createShader(sky),
    );
    _paintGlow(canvas, const Offset(245, _horizon - 14), 130);
    // 먼 나무 띠
    final Paint tree = Paint()..color = BsSceneColors.treeLine;
    for (int index = 0; index < 31; index++) {
      final double radius = 7 + (index * 37) % 9.0;
      canvas.drawCircle(
        Offset(index * 12 - 8, _horizon + 2 - radius * 0.3),
        radius,
        tree,
      );
    }
  }

  void _paintGlow(Canvas canvas, Offset center, double radius) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          colors: <Color>[BsSceneColors.skyGlow, BsSceneColors.transparent],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  void _paintGround(Canvas canvas) {
    canvas.drawRect(
      const Rect.fromLTRB(0, _horizon, designWidth, designHeight),
      Paint()..color = BsSceneColors.ground,
    );
    // 원근 잔디 줄무늬: 가까울수록 넓게
    final Paint stripe = Paint()..color = BsSceneColors.stripe;
    double top = _horizon + 4;
    double height = 3;
    while (top < designHeight) {
      canvas.drawRect(Rect.fromLTWH(0, top, designWidth, height), stripe);
      top += height * 2;
      height *= 1.35;
    }
    canvas.drawPath(
      Path()..addPolygon(const <Offset>[
        Offset(40, designHeight),
        Offset(180, _horizon + 6),
        Offset(248, _horizon + 6),
        Offset(300, designHeight),
      ], true),
      Paint()..color = BsSceneColors.fairway,
    );
    canvas.drawOval(
      Rect.fromCenter(center: _flag, width: 62, height: 13),
      Paint()..color = BsSceneColors.green,
    );
  }

  void _paintFlag(Canvas canvas) {
    _paintShadow(canvas, _flag + const Offset(5, 0), 12);
    canvas.drawLine(
      _flag,
      _flag - const Offset(0, 26),
      Paint()
        ..color = BsSceneColors.flagPole
        ..strokeWidth = 1.5,
    );
    canvas.drawPath(
      Path()..addPolygon(<Offset>[
        _flag - const Offset(0, 26),
        _flag + const Offset(13, -22),
        _flag - const Offset(0, 18),
      ], true),
      Paint()..color = BsSceneColors.flag,
    );
  }

  /// 3차 베지어 위의 점: 타석 > 정점 > 깃발
  Offset _pointAt(double t) {
    final double rest = 1 - t;
    return _tee * (rest * rest * rest) +
        _apexStart * (3 * rest * rest * t) +
        _apexEnd * (3 * rest * t * t) +
        _flag * (t * t * t);
  }

  void _paintFlight(Canvas canvas) {
    final int segmentCount = (flight * _flightSegments).ceil();
    // 땅 그림자: 타석에서 깃발까지 일직선
    final Offset groundNow = Offset.lerp(
      _tee,
      _flag,
      1 - (1 - flight) * (1 - flight),
    )!;
    canvas.drawLine(
      _tee,
      groundNow,
      Paint()
        ..color = BsSceneColors.shadow.withValues(alpha: 0.35)
        ..strokeWidth = 2,
    );
    // 멀어질수록 가늘어지는 선 (바깥 번짐 + 심)
    for (final (double widthFactor, double opacity) in <(double, double)>[
      (2.6, 0.18),
      (1, 1),
    ]) {
      // 조각을 불투명하게 그린 뒤 층째로 옅게 (겹치는 이음매가 진해지지 않음)
      canvas.saveLayer(
        null,
        Paint()..color = lineColor.withValues(alpha: opacity),
      );
      final Paint line = Paint()
        ..color = lineColor.withValues(alpha: 1)
        ..strokeCap = StrokeCap.round;
      Offset previous = _pointAt(0);
      for (int index = 1; index <= segmentCount; index++) {
        final double t = math.min(flight, index / _flightSegments);
        final Offset point = _pointAt(t);
        line.strokeWidth = _lineWidthAt(t) * widthFactor;
        canvas.drawLine(previous, point, line);
        previous = point;
      }
      canvas.restore();
    }
    if (flight < 1) {
      final double radius = 11 - 8 * math.pow(flight, 0.6).toDouble();
      _paintShadow(canvas, groundNow, radius * 2);
      _paintBall(canvas, _pointAt(flight), radius);
      return;
    }
    for (int ring = 0; ring < 3; ring++) {
      final double phase = (landing * 1.4 + ring / 3) % 1;
      canvas.drawOval(
        Rect.fromCenter(
          center: _flag,
          width: 14 + phase * 80,
          height: 4 + phase * 18,
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = BsSceneColors.ripple.withValues(
            alpha: (1 - phase) * (1 - landing * 0.6) * 0.5,
          ),
      );
    }
    _paintBall(canvas, _flag - const Offset(0, 2), 3);
  }

  double _lineWidthAt(double t) => 7 - 5.5 * t;

  void _paintShadow(Canvas canvas, Offset center, double radius) {
    canvas.drawOval(
      Rect.fromCenter(center: center, width: radius * 2, height: radius * 0.6),
      Paint()
        ..shader = const RadialGradient(
          colors: <Color>[BsSceneColors.shadow, BsSceneColors.transparent],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  /// 왼쪽 위 광원의 딤플 공
  void _paintBall(Canvas canvas, Offset center, double radius) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.4),
          colors: <Color>[BsSceneColors.ballLight, BsSceneColors.ballShade],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    if (radius < 8) return;
    final Paint dimple = Paint()..color = BsSceneColors.ballDimple;
    for (final Offset spot in const <Offset>[
      Offset(-0.3, -0.1),
      Offset(0.15, -0.4),
      Offset(0.35, 0.1),
      Offset(-0.05, 0.35),
      Offset(0.05, 0),
    ]) {
      canvas.drawCircle(center + spot * radius, radius * 0.11, dimple);
    }
  }

  @override
  bool shouldRepaint(SaveScenePainter oldDelegate) =>
      oldDelegate.flight != flight ||
      oldDelegate.landing != landing ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.isFlightShown != isFlightShown;
}
