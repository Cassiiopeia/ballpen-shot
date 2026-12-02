import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_ground_fade.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';

/// 지면 페이드 마스크: 층에 그린 선의 출발 구간을 경로를 따라 지움 (dstOut 선 1회)
/// 출발 구간 경로 + 출발점 > 불투명 도달 지점 직선 그라데이션 (정지점은 경로 길이로 계산)
/// 화면 좌표 표본이 같으면 경로와 셰이더 재사용
class TrajectoryGroundFadeMask {
  // 그라데이션 정지점 수 (smoothstep 곡선을 나누는 칸 + 1)
  static const int _gradientStopCount = 17;

  // 지우개 굵기: 그린 굵기 대비 배율 + 고정 여유 (논리 픽셀, 안티앨리어싱 테두리 포함)
  static const double _eraseWidthFactor = 1.25;
  static const double _eraseMarginPixels = 2;

  static const Color _eraseMask = Color.from(
    alpha: 1,
    red: 0,
    green: 0,
    blue: 0,
  );

  int _cachedGeometryRevision = -1;
  bool _hasFadeZone = false;
  final Path _fadeZonePath = Path();
  final Paint _erasePaint = Paint()
    ..blendMode = BlendMode.dstOut
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// 층 안에 그린 선의 출발 구간 지우기 (drawnWidthPixels: 이 층에 그린 가장 굵은 선)
  void erase(
    Canvas canvas,
    TrajectoryVisiblePath visiblePath, {
    required double drawnWidthPixels,
  }) {
    _resolveCache(visiblePath);
    if (!_hasFadeZone) {
      return;
    }
    _erasePaint.strokeWidth =
        drawnWidthPixels * _eraseWidthFactor + _eraseMarginPixels;
    canvas.drawPath(_fadeZonePath, _erasePaint);
  }

  /// 표본이 바뀌면 출발 구간 경로와 그라데이션 다시 만듦
  void _resolveCache(TrajectoryVisiblePath visiblePath) {
    if (visiblePath.geometryRevision == _cachedGeometryRevision) {
      return;
    }
    _cachedGeometryRevision = visiblePath.geometryRevision;
    final samples = visiblePath.screenSamples;
    final lengths = visiblePath.cumulativeLengthsPixels;
    final fadeEndLength = visiblePath.groundFadeEndLengthPixels;

    // 출발 구간 경로 (불투명 도달 지점을 넘는 첫 표본까지)
    _fadeZonePath
      ..reset()
      ..moveTo(samples.first.dx, samples.first.dy);
    var fadeEndSampleIndex = 0;
    for (var index = 1; index < samples.length; index++) {
      _fadeZonePath.lineTo(samples[index].dx, samples[index].dy);
      fadeEndSampleIndex = index;
      if (lengths[index] >= fadeEndLength) break;
    }
    final launchPoint = samples.first;
    final fadeEndPoint = samples[fadeEndSampleIndex];
    _hasFadeZone = fadeEndLength > 0 && fadeEndPoint != launchPoint;
    if (!_hasFadeZone) {
      return;
    }
    _erasePaint.shader = _buildEraseShader(visiblePath, fadeEndPoint);
  }

  /// 경로 길이별 지울 양 > 출발점 > 불투명 도달 지점 직선 위 정지점
  /// 정지점 위치 = 경로 위 점을 직선에 투영한 비율 (단조 증가로 보정)
  Shader _buildEraseShader(
    TrajectoryVisiblePath visiblePath,
    Offset fadeEndPoint,
  ) {
    final launchPoint = visiblePath.launchPoint;
    final fadeEndLength = visiblePath.groundFadeEndLengthPixels;
    final chord = fadeEndPoint - launchPoint;
    final chordLengthSquared = chord.dx * chord.dx + chord.dy * chord.dy;
    final colors = <Color>[];
    final stops = <double>[];
    var previousStop = 0.0;
    for (var stopIndex = 0; stopIndex < _gradientStopCount; stopIndex++) {
      final lengthPixels = fadeEndLength * stopIndex / (_gradientStopCount - 1);
      final pointOffset = visiblePath.pointAtLength(lengthPixels) - launchPoint;
      final projectedRatio =
          (pointOffset.dx * chord.dx + pointOffset.dy * chord.dy) /
          chordLengthSquared;
      previousStop = projectedRatio.clamp(previousStop, 1.0);
      stops.add(previousStop);
      colors.add(
        _eraseMask.withValues(
          alpha:
              1 - TrajectoryGroundFade.opacityAt(lengthPixels, fadeEndLength),
        ),
      );
    }
    return Gradient.linear(launchPoint, fadeEndPoint, colors, stops);
  }
}
