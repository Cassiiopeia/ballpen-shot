import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 출발 페이드: 출발점 둘레에서 선이 투명 > 불투명으로 나타나게 하는 방사형 셰이더
/// 출발점과 반지름이 같으면 셰이더 재사용
class TrajectoryLaunchFade {
  // 불투명도 곡선: 중간 지점 위치(반지름 대비)와 그 지점의 불투명도 (출발점 쪽이 더 오래 옅음)
  static const double _fadeMiddleStop = 0.45;
  static const double _fadeMiddleOpacity = 0.16;
  static const List<double> _fadeStops = <double>[0, _fadeMiddleStop, 1];

  static const Color _opaqueMask = Color.from(
    alpha: 1,
    red: 0,
    green: 0,
    blue: 0,
  );
  static const Color _middleMask = Color.from(
    alpha: 1 - _fadeMiddleOpacity,
    red: 0,
    green: 0,
    blue: 0,
  );
  static const Color _clearMask = Color.from(
    alpha: 0,
    red: 0,
    green: 0,
    blue: 0,
  );

  Offset? _cachedCenter;
  double _cachedRadiusPixels = -1;
  final Map<Color, Shader> _inkShaders = <Color, Shader>{};
  final Paint _erasePaint = Paint()..blendMode = BlendMode.dstOut;

  /// 색 > 출발점에서 투명, 반지름 밖에서 그 색인 셰이더 (일정한 색의 선에 직접 사용)
  /// 한 색은 항상 같은 radiusFactor로 호출
  Shader inkShaderFor(
    TrajectoryVisiblePath visiblePath,
    Color color, {
    double radiusFactor = 1,
  }) {
    _resolveCache(visiblePath);
    return _inkShaders[color] ??= Gradient.radial(
      visiblePath.launchPoint,
      visiblePath.launchFadeRadiusPixels * radiusFactor,
      <Color>[
        color.withValues(alpha: 0),
        color.withValues(alpha: color.a * _fadeMiddleOpacity),
        color,
      ],
      _fadeStops,
    );
  }

  /// 층에 그린 선의 출발점 둘레를 지움 (구간별로 그린 선에 사용, 층 안에서만 호출)
  void erase(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    double radiusFactor = 1,
  }) {
    _resolveCache(visiblePath);
    final launchPoint = visiblePath.launchPoint;
    _erasePaint.shader ??= Gradient.radial(
      Offset.zero,
      visiblePath.launchFadeRadiusPixels,
      const <Color>[_opaqueMask, _middleMask, _clearMask],
      _fadeStops,
    );
    canvas
      ..save()
      ..translate(launchPoint.dx, launchPoint.dy)
      ..scale(radiusFactor)
      ..drawCircle(Offset.zero, visiblePath.launchFadeRadiusPixels, _erasePaint)
      ..restore();
  }

  /// 출발점이나 반지름이 바뀌면 셰이더 버림
  void _resolveCache(TrajectoryVisiblePath visiblePath) {
    if (visiblePath.launchPoint == _cachedCenter &&
        visiblePath.launchFadeRadiusPixels == _cachedRadiusPixels) {
      return;
    }
    _cachedCenter = visiblePath.launchPoint;
    _cachedRadiusPixels = visiblePath.launchFadeRadiusPixels;
    _inkShaders.clear();
    _erasePaint.shader = null;
  }
}
