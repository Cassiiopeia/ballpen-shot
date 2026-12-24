import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 선 위 강조 효과: 흐름(선을 따라 지나가는 빛), 정점 반짝임, 착지 파동·터짐
/// 진행률은 TrajectoryAccentTiming이 영상 시각으로 정함, 크기는 해당 지점 원근 굵기 기준
class TrajectoryAccentLayer {
  // 강조 효과 크기 기준 굵기의 하한 (선 굵기 대비): 먼 착지·머리에서도 효과가 보이는 크기
  static const double minimumAccentWidthRatio = 0.6;

  // 흐름: 빛 띠 길이(보이는 구간 대비), 굵기(선 굵기 대비), 섞는 흰색 비율
  static const double _flowBandLengthRatio = 0.16;
  static const double _flowWidthRatio = 0.6;
  static const double _flowWhiteMixRatio = 0.75;
  static const List<double> _flowStops = <double>[0, 0.5, 1];

  // 정점: 정점으로 보지 않는 양 끝 범위(표본 비율), 나타나는 데 걸리는 머리 이동(표본 비율)
  static const double _apexEdgeExclusionRatio = 0.04;
  static const double _apexRevealSampleRatio = 0.06;
  // 별 반지름(선 굵기 대비), 최소(논리 픽셀), 나타날 때 커지는 폭, 안쪽 반지름 비율, 빛무리 배율과 블러
  static const double _apexRadiusRatio = 1.7;
  static const double _apexMinimumRadiusPixels = 4;
  static const double _apexRevealOvershoot = 0.6;
  static const double _apexInnerRadiusRatio = 0.28;
  static const double _apexGlowRadiusRatio = 1.1;
  static const double _apexGlowSigmaRatio = 0.6;

  // 파동: 고리 2개 시작 간격(진행률), 반지름 시작·퍼짐(선 굵기 대비), 납작함(세로/가로), 고리 굵기
  static const double _rippleSecondRingDelay = 0.22;
  static const double _rippleStartRadiusRatio = 1.5;
  static const double _rippleSpreadRadiusRatio = 8;
  static const double _rippleFlatnessRatio = 0.32;
  static const double _rippleRingWidthRatio = 0.4;
  static const double _rippleWhiteMixRatio = 0.55;

  // 터짐: 빛줄기 수, 펼침 각(위쪽 기준 양옆), 안·바깥 반지름 시작과 퍼짐(선 굵기 대비), 섬광
  static const int _burstRayCount = 9;
  static const double _burstSpreadRadians = 1.35;
  static const double _burstInnerStartRatio = 1;
  static const double _burstInnerSpreadRatio = 3.5;
  static const double _burstOuterStartRatio = 2;
  static const double _burstOuterSpreadRatio = 7;
  static const double _burstRayWidthRatio = 0.42;
  static const double _burstFlashRadiusRatio = 2.2;
  static const double _burstWhiteMixRatio = 0.35;

  static const Color _white = Color.from(alpha: 1, red: 1, green: 1, blue: 1);

  final Paint _flowPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..blendMode = BlendMode.plus;
  final Path _flowPath = Path();
  final Path _starPath = Path();
  final Paint _starPaint = Paint()..color = _white;
  final Paint _glowPaint = Paint();
  final Paint _ringPaint = Paint()..style = PaintingStyle.stroke;
  final Paint _rayPaint = Paint()..strokeCap = StrokeCap.round;

  /// 흐름: 보이는 구간 위 phase(0..1) 위치에 짧은 빛 띠, 양 끝에서는 흐려짐
  void drawFlow(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    required double phase,
    required double strokeWidthPixels,
    required Color Function(double pathProgress) colorAt,
  }) {
    final double tailIndex = visiblePath.sampleIndexes.first;
    final double headIndex = visiblePath.sampleIndexes.last;
    final double visibleRange = headIndex - tailIndex;
    if (visibleRange <= 0) return;
    final double centerIndex = tailIndex + visibleRange * phase;
    final double halfBand = visibleRange * _flowBandLengthRatio / 2;
    final double bandStart = math.max(tailIndex, centerIndex - halfBand);
    final double bandEnd = math.min(headIndex, centerIndex + halfBand);
    if (bandEnd <= bandStart) return;
    _buildFlowPath(visiblePath, bandStart, bandEnd);
    // 선 양 끝에서 0, 가운데서 1 (바퀴가 바뀔 때 끊김 없음)
    final double envelope = math.sin(math.pi * phase);
    final Color flowColor = Color.lerp(
      colorAt(visiblePath.pathProgressAt(centerIndex)),
      _white,
      _flowWhiteMixRatio,
    )!;
    _flowPaint
      ..strokeWidth =
          strokeWidthPixels *
          visiblePath.depthWidthFactorAt(centerIndex) *
          _flowWidthRatio
      ..shader = Gradient.linear(
        visiblePath.pointAtSampleIndex(centerIndex - halfBand),
        visiblePath.pointAtSampleIndex(centerIndex + halfBand),
        <Color>[
          flowColor.withValues(alpha: 0),
          flowColor.withValues(alpha: envelope),
          flowColor.withValues(alpha: 0),
        ],
        _flowStops,
      );
    canvas.drawPath(_flowPath, _flowPaint);
  }

  void _buildFlowPath(
    TrajectoryVisiblePath visiblePath,
    double bandStart,
    double bandEnd,
  ) {
    final Offset start = visiblePath.pointAtSampleIndex(bandStart);
    _flowPath
      ..reset()
      ..moveTo(start.dx, start.dy);
    for (var index = bandStart.floor() + 1; index < bandEnd; index++) {
      final Offset point = visiblePath.screenSamples[index];
      _flowPath.lineTo(point.dx, point.dy);
    }
    final Offset end = visiblePath.pointAtSampleIndex(bandEnd);
    _flowPath.lineTo(end.dx, end.dy);
  }

  /// 정점 반짝임: 화면상 가장 높은 표본, 머리가 지난 뒤 크게 나타나 제자리 크기로 (보이는 구간 안일 때만)
  void drawApex(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    required double startProgress,
    required double endProgress,
    required double strokeWidthPixels,
    required Color color,
  }) {
    final double? apexIndex = findApexSampleIndex(visiblePath.screenSamples);
    if (apexIndex == null) return;
    final double lastIndex = visiblePath.lastSampleIndex;
    final double headIndex = endProgress * lastIndex;
    if (apexIndex < startProgress * lastIndex || apexIndex > headIndex) return;
    final double reveal = math.min(
      1,
      (headIndex - apexIndex) / (lastIndex * _apexRevealSampleRatio),
    );
    final double radius =
        math.max(
          _apexMinimumRadiusPixels,
          strokeWidthPixels *
              visiblePath.depthWidthFactorAt(apexIndex) *
              _apexRadiusRatio,
        ) *
        (1 + _apexRevealOvershoot * (1 - reveal)) *
        math.min(1, reveal * 2);
    if (radius <= 0) return;
    final Offset center = visiblePath.screenSamples[apexIndex.round()];
    _glowPaint
      ..color = color
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        radius * _apexGlowSigmaRatio,
      );
    canvas.drawCircle(center, radius * _apexGlowRadiusRatio, _glowPaint);
    _buildStarPath(center, radius);
    canvas.drawPath(_starPath, _starPaint);
  }

  /// 화면 좌표 표본 > 정점 표본 인덱스 (가장 높은 점이 양 끝 근처면 정점 없음 = null)
  static double? findApexSampleIndex(List<Offset> screenSamples) {
    if (screenSamples.length < 3) return null;
    var apexIndex = 0;
    for (var index = 1; index < screenSamples.length; index++) {
      if (screenSamples[index].dy < screenSamples[apexIndex].dy) {
        apexIndex = index;
      }
    }
    final double edgeSamples = screenSamples.length * _apexEdgeExclusionRatio;
    if (apexIndex <= edgeSamples ||
        apexIndex >= screenSamples.length - 1 - edgeSamples) {
      return null;
    }
    return apexIndex.toDouble();
  }

  /// 꼭짓점 4개 별: 바깥 반지름 radius, 안쪽 반지름 radius x 0.28
  void _buildStarPath(Offset center, double radius) {
    _starPath.reset();
    const int pointCount = 8;
    for (var pointIndex = 0; pointIndex < pointCount; pointIndex++) {
      final double angle = -math.pi / 2 + pointIndex * math.pi / 4;
      final double pointRadius = pointIndex.isEven
          ? radius
          : radius * _apexInnerRadiusRatio;
      final Offset point =
          center + Offset(math.cos(angle), math.sin(angle)) * pointRadius;
      if (pointIndex == 0) {
        _starPath.moveTo(point.dx, point.dy);
      } else {
        _starPath.lineTo(point.dx, point.dy);
      }
    }
    _starPath.close();
  }

  /// 착지 효과 1프레임: progress 0..1, landingWidthPixels는 착지점 원근 굵기
  void drawLanding(
    Canvas canvas, {
    required TrajectoryLandingEffect effect,
    required Offset center,
    required double progress,
    required double landingWidthPixels,
    required Color color,
  }) {
    switch (effect) {
      case TrajectoryLandingEffect.ripple:
        _drawRipple(canvas, center, progress, landingWidthPixels, color);
      case TrajectoryLandingEffect.burst:
        _drawBurst(canvas, center, progress, landingWidthPixels, color);
      case TrajectoryLandingEffect.marker:
      case TrajectoryLandingEffect.none:
        return;
    }
  }

  /// 파동: 바닥에 납작하게 퍼지는 고리 2개 (뒤 고리는 늦게 시작), 퍼질수록 가늘고 투명
  void _drawRipple(
    Canvas canvas,
    Offset center,
    double progress,
    double widthPixels,
    Color color,
  ) {
    final Color ringColor = Color.lerp(color, _white, _rippleWhiteMixRatio)!;
    for (final double delay in const <double>[0, _rippleSecondRingDelay]) {
      final double ringProgress = (progress - delay) / (1 - delay);
      if (ringProgress <= 0) continue;
      final double eased = 1 - (1 - ringProgress) * (1 - ringProgress);
      final double radiusX =
          widthPixels *
          (_rippleStartRadiusRatio + _rippleSpreadRadiusRatio * eased);
      _ringPaint
        ..strokeWidth = math.max(
          1,
          widthPixels * _rippleRingWidthRatio * (1 - eased),
        )
        ..color = ringColor.withValues(alpha: 1 - ringProgress);
      canvas.drawOval(
        Rect.fromCenter(
          center: center,
          width: radiusX * 2,
          height: radiusX * 2 * _rippleFlatnessRatio,
        ),
        _ringPaint,
      );
    }
  }

  /// 터짐: 첫 순간 흰 섬광 > 위쪽 부채꼴로 뻗으며 사라지는 짧은 빛줄기
  void _drawBurst(
    Canvas canvas,
    Offset center,
    double progress,
    double widthPixels,
    Color color,
  ) {
    final double eased = 1 - (1 - progress) * (1 - progress);
    final double fade = 1 - progress;
    _glowPaint
      ..color = _white.withValues(alpha: fade)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, widthPixels);
    canvas.drawCircle(
      center,
      widthPixels * _burstFlashRadiusRatio * fade,
      _glowPaint,
    );
    _rayPaint
      ..strokeWidth = math.max(1, widthPixels * _burstRayWidthRatio * fade)
      ..color = Color.lerp(
        color,
        _white,
        _burstWhiteMixRatio,
      )!.withValues(alpha: fade);
    final double innerRadius =
        widthPixels * (_burstInnerStartRatio + _burstInnerSpreadRatio * eased);
    final double outerRadius =
        widthPixels * (_burstOuterStartRatio + _burstOuterSpreadRatio * eased);
    for (var rayIndex = 0; rayIndex < _burstRayCount; rayIndex++) {
      final double angle =
          -math.pi / 2 +
          _burstSpreadRadians * (2 * rayIndex / (_burstRayCount - 1) - 1);
      final Offset direction = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + direction * innerRadius,
        center + direction * outerRadius,
        _rayPaint,
      );
    }
  }
}
