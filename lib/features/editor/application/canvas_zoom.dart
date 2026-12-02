import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// 캔버스 확대 상태: 배율(1..5)과 이동, 뷰포트 위치 <-> 확대 전 캔버스 위치
@immutable
class CanvasZoom {
  const CanvasZoom({this.scale = minimumScale, this.translation = Offset.zero});

  static const CanvasZoom identity = CanvasZoom();

  static const double minimumScale = 1;
  static const double maximumScale = 5;

  // 손을 뗐을 때 이 배율 미만이면 원래 크기로 맞춤
  static const double snapToIdentityScale = 1.05;

  // 영상 가장자리를 뷰포트 안쪽으로 끌어올 수 있는 최대 비율 (도구 줄에 가린 부분을 옮겨서 조작)
  static const double _maximumEdgeInsetFraction = 0.5;

  final double scale;

  // 확대된 캔버스 왼쪽 위 모서리의 뷰포트 안 위치
  final Offset translation;

  bool get isZoomed => scale > minimumScale;

  /// 뷰포트 위치 > 확대 전 캔버스 위치
  Offset toCanvasPosition(Offset viewportPosition) {
    return (viewportPosition - translation) / scale;
  }

  /// 확대 전 캔버스 위치 > 뷰포트 위치
  Offset toViewportPosition(Offset canvasPosition) {
    return canvasPosition * scale + translation;
  }

  /// 확대·이동 한 걸음: 이전 초점 아래 있던 캔버스 위치가 새 초점 아래에 오게 유지
  CanvasZoom transformedBy({
    required Offset focalPoint,
    required double scaleFactor,
    required Offset focalPointDelta,
    required Size viewportSize,
  }) {
    final Offset focalCanvasPosition = toCanvasPosition(
      focalPoint - focalPointDelta,
    );
    final double nextScale = clampDouble(
      scale * scaleFactor,
      minimumScale,
      maximumScale,
    );
    return CanvasZoom(
      scale: nextScale,
      translation: _clampTranslation(
        focalPoint - focalCanvasPosition * nextScale,
        nextScale,
        viewportSize,
      ),
    );
  }

  /// 손을 뗀 뒤 상태: 거의 1배면 원래 크기
  CanvasZoom settled() => scale < snapToIdentityScale ? identity : this;

  /// 두 확대 상태 사이 보간 (0: begin, 1: end)
  static CanvasZoom lerp(CanvasZoom begin, CanvasZoom end, double progress) {
    if (progress <= 0) return begin;
    if (progress >= 1) return end;
    return CanvasZoom(
      scale: lerpDouble(begin.scale, end.scale, progress)!,
      translation: Offset.lerp(begin.translation, end.translation, progress)!,
    );
  }

  /// 이동 범위 제한: 1배는 이동 없음, 확대할수록 가장자리 여유가 뷰포트 절반까지 늘어남
  static Offset _clampTranslation(
    Offset translation,
    double scale,
    Size viewportSize,
  ) {
    final double edgeInsetFraction = math.min(
      _maximumEdgeInsetFraction,
      scale - minimumScale,
    );
    final double horizontalInset = viewportSize.width * edgeInsetFraction;
    final double verticalInset = viewportSize.height * edgeInsetFraction;
    return Offset(
      clampDouble(
        translation.dx,
        viewportSize.width * (1 - scale) - horizontalInset,
        horizontalInset,
      ),
      clampDouble(
        translation.dy,
        viewportSize.height * (1 - scale) - verticalInset,
        verticalInset,
      ),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is CanvasZoom &&
        other.scale == scale &&
        other.translation == translation;
  }

  @override
  int get hashCode => Object.hash(scale, translation);
}
