import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 비행 중 머리 효과: 빛(맥동하는 빛무리 + 십자 빛줄기), 불꽃(머리 뒤로 흩어지며 떨어지는 불티)
/// 모든 움직임은 영상 시각으로 정해짐 > 편집 화면·영상 저장 같은 그림, 크기는 머리 원근 굵기 기준
class TrajectoryHeadAccent {
  // 빛: 빛무리 반지름(머리 굵기 대비), 맥동 주기와 폭
  static const double _flareRadiusRatio = 3.2;
  static const int _flarePulseMicroseconds = 260000;
  static const double _flarePulseAmplitude = 0.12;
  // 빛줄기: 가로·세로 길이(머리 굵기 대비), 굵기(논리 픽셀), 불투명도
  static const double _flareHorizontalRayRatio = 7;
  static const double _flareVerticalRayRatio = 4;
  static const double _flareRayWidthPixels = 1.2;
  static const double _flareRayOpacity = 0.75;
  // 빛무리 색 단계: 흰 중심 > 스타일 색 > 투명
  static const List<double> _flareStops = <double>[0, 0.28, 1];
  static const double _flareColorOpacity = 0.85;
  // 빛줄기 색 단계: 양 끝 투명 > 가운데 흰색
  static const List<double> _rayStops = <double>[0, 0.5, 1];

  // 불꽃: 불티 수, 불티 하나가 사라지기까지 시간
  static const int _sparkCount = 22;
  static const int _sparkLifeMicroseconds = 420000;
  // 불티 이동 거리·낙하 거리·크기 (머리 굵기 대비), 최소 반지름(논리 픽셀)
  static const double _sparkMinimumTravelRatio = 2.2;
  static const double _sparkTravelRangeRatio = 3.6;
  static const double _sparkFallRatio = 3;
  static const double _sparkRadiusRatio = 0.5;
  static const double _sparkMinimumRadiusPixels = 0.6;
  // 불티 색: 스타일 색 > 금빛 섞는 최대 비율, 머리 흰 심지 반지름(머리 굵기 대비)
  static const double _sparkGoldMixRange = 0.65;
  static const double _sparkCoreRadiusRatio = 0.48;

  static const Color _white = Color.from(alpha: 1, red: 1, green: 1, blue: 1);
  static const Color _gold = Color.from(
    alpha: 1,
    red: 1,
    green: 0.86,
    blue: 0.45,
  );

  final Paint _flarePaint = Paint();
  final Paint _rayPaint = Paint()..strokeWidth = _flareRayWidthPixels;
  final Paint _sparkPaint = Paint()..blendMode = BlendMode.plus;
  final Paint _corePaint = Paint()..color = _white;

  /// 머리 효과 그리기 (공·끔은 그리지 않음). headWidthPixels는 원근 반영 머리 굵기
  void draw(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    required TrajectoryHeadEffect effect,
    required TrajectoryCurve curve,
    required Duration time,
    required double headWidthPixels,
    required Color headColor,
  }) {
    switch (effect) {
      case TrajectoryHeadEffect.flare:
        _drawFlare(canvas, visiblePath.head, time, headWidthPixels, headColor);
      case TrajectoryHeadEffect.sparks:
        _drawSparks(
          canvas,
          visiblePath,
          curve,
          time,
          headWidthPixels,
          headColor,
        );
      case TrajectoryHeadEffect.none || TrajectoryHeadEffect.ball:
        return;
    }
  }

  /// 빛: 맥동하는 방사형 빛무리 > 가로·세로 빛줄기
  void _drawFlare(
    Canvas canvas,
    Offset head,
    Duration time,
    double headWidthPixels,
    Color headColor,
  ) {
    final double pulse =
        1 +
        _flarePulseAmplitude *
            math.sin(
              2 * math.pi * time.inMicroseconds / _flarePulseMicroseconds,
            );
    final double radius = headWidthPixels * _flareRadiusRatio * pulse;
    _flarePaint.shader = Gradient.radial(head, radius, <Color>[
      _white,
      headColor.withValues(alpha: _flareColorOpacity),
      headColor.withValues(alpha: 0),
    ], _flareStops);
    canvas.drawCircle(head, radius, _flarePaint);
    _drawRay(
      canvas,
      head,
      Offset(headWidthPixels * _flareHorizontalRayRatio * pulse, 0),
    );
    _drawRay(
      canvas,
      head,
      Offset(0, headWidthPixels * _flareVerticalRayRatio * pulse),
    );
  }

  /// 빛줄기 하나: 가운데 흰색 > 양 끝 투명
  void _drawRay(Canvas canvas, Offset center, Offset halfLength) {
    final Offset start = center - halfLength;
    final Offset end = center + halfLength;
    _rayPaint.shader = Gradient.linear(start, end, <Color>[
      _white.withValues(alpha: 0),
      _white.withValues(alpha: _flareRayOpacity),
      _white.withValues(alpha: 0),
    ], _rayStops);
    canvas.drawLine(start, end, _rayPaint);
  }

  /// 불꽃: 불티마다 지난 머리 위치에서 출발 > 무작위 방향으로 퍼지며 아래로 떨어지고 작아짐 > 흰 심지
  void _drawSparks(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath,
    TrajectoryCurve curve,
    Duration time,
    double headWidthPixels,
    Color headColor,
  ) {
    final double lifeCycles = time.inMicroseconds / _sparkLifeMicroseconds;
    for (var sparkIndex = 0; sparkIndex < _sparkCount; sparkIndex++) {
      // 불티 나이 0..1, 같은 불티 번호도 주기마다 다른 방향 (영상 시각 기준 고정 난수)
      final double phase = lifeCycles + sparkIndex / _sparkCount;
      final double age = phase - phase.floor();
      final int generation = phase.floor() * _sparkCount + sparkIndex;
      final Duration emitTime =
          time - Duration(microseconds: (age * _sparkLifeMicroseconds).round());
      if (emitTime < curve.startTime) continue;
      final Offset origin = visiblePath.pointAtSampleIndex(
        curve.progressAt(emitTime) * visiblePath.lastSampleIndex,
      );
      final double angle = 2 * math.pi * _random(generation, 1);
      final double travel =
          headWidthPixels *
          (_sparkMinimumTravelRatio +
              _sparkTravelRangeRatio * _random(generation, 2)) *
          age;
      final Offset position =
          origin +
          Offset(math.cos(angle), math.sin(angle)) * travel +
          Offset(0, headWidthPixels * _sparkFallRatio * age * age);
      _sparkPaint.color = Color.lerp(
        headColor,
        _gold,
        _sparkGoldMixRange * _random(generation, 3),
      )!.withValues(alpha: 1 - age);
      canvas.drawCircle(
        position,
        math.max(
          _sparkMinimumRadiusPixels,
          headWidthPixels * _sparkRadiusRatio * (1 - age),
        ),
        _sparkPaint,
      );
    }
    canvas.drawCircle(
      visiblePath.head,
      headWidthPixels * _sparkCoreRadiusRatio,
      _corePaint,
    );
  }

  /// 정수 2개 > 0..1 고정 난수 (같은 입력은 같은 값)
  static double _random(int seed, int channel) {
    final double scaledSine =
        math.sin(seed * 12.9898 + channel * 78.233) * 43758.5453;
    return scaledSine - scaledSine.floor();
  }
}
