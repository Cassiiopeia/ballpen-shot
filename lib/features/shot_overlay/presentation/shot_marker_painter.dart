import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/l10n/device_localizations.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_texts.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_window.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/scene_marker_label_painter.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/scene_marker_shape_painter.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_depth.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';

/// 표식 그리기 (편집 화면 층·영상 저장 겹침 그림 공용): 타구마다 타석(첫 점)·타깃(옮긴 자리, 없으면 착지 점)
/// 저장 좌표 > 지금 시각 프레임 좌표(선과 같은 카메라 움직임 변환) > 보이는 구간 페이드(ShotMarkerWindow)
/// 크기는 영상 폭 기준 비율 x 크기 %, 먼 타깃은 선 원근 끝 배율(표식이 읽히는 하한 있음), 라벨은 반전돼도 바로 읽힘
class ShotMarkerPainter extends CustomPainter {
  ShotMarkerPainter({
    required this.flights,
    required this.markers,
    required this.windows,
    required this.readPosition,
    required this.isMirrored,
    required this.distanceUnit,
    super.repaint,
  });

  // 크기 기준 영상 폭 (논리 픽셀, 궤적 굵기 기준과 같음)
  static const double _referenceWidthPixels = 390;
  // 먼 타깃 크기 배율 하한 (선 끝 원근 배율이 더 작아도 표식이 읽히는 크기)
  static const double _minimumTargetDepthFactor = 0.6;
  static final double _targetDepthFactor = math.max(
    TrajectoryDepth.widthFactorForDistanceRatio(
      TrajectoryDepth.estimateDistanceRatio(1),
    ),
    _minimumTargetDepthFactor,
  );

  final List<BallFlight> flights;
  final ShotMarkerSettings markers;
  final List<ShotMarkerWindow> windows;

  // 매 프레임 현재 영상 시각
  final Duration Function() readPosition;

  // 그리는 캔버스가 좌우 반전됨 (라벨 글자만 다시 뒤집음)
  final bool isMirrored;
  // 거리 라벨 단위
  final DistanceUnit distanceUnit;

  /// 착지 점 위로 타깃 표식·라벨이 차지하는 높이 (타깃을 옮겼거나 꺼졌으면 0)
  static double landingStackHeight(
    BallFlight flight,
    ShotMarkerSettings markers, {
    required double canvasWidth,
    required DistanceUnit distanceUnit,
  }) {
    if (!markers.isTargetVisible || flight.targetPosition != null) return 0;
    final double scale = _scaleOf(markers, canvasWidth);
    final String? labelText = ShotMarkerTexts.toTargetLabelText(
      markers.targetLabel,
      distance: flight.targetDistance,
      displayUnit: distanceUnit,
      targetText: lookupDeviceLocalizations().videoTargetLabel,
    );
    return SceneMarkerShapePainter.targetHeightOf(
          markers.targetShape,
          scale * _targetDepthFactor,
        ) +
        (labelText == null
            ? 0
            : SceneMarkerLabelPainter().heightOf(
                labelText,
                markers.targetLabelStyle,
                scale,
              ));
  }

  static double _scaleOf(ShotMarkerSettings markers, double canvasWidth) =>
      canvasWidth / _referenceWidthPixels * markers.sizePercent / 100;

  final SceneMarkerShapePainter _shapePainter = SceneMarkerShapePainter();
  final SceneMarkerLabelPainter _labelPainter = SceneMarkerLabelPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (!markers.hasVisibleMarker || size.isEmpty) return;
    final Duration time = readPosition();
    final double scale = _scaleOf(markers, size.width);
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    for (final ShotMarkerWindow window in windows) {
      final double opacity = window.opacityAt(time);
      if (opacity <= 0 || window.flightIndex >= flights.length) continue;
      final bool isFaded = opacity < 1;
      if (isFaded) {
        canvas.saveLayer(
          Offset.zero & size,
          Paint()
            ..color = BsColors.sceneMarkerStroke.withValues(alpha: opacity),
        );
      }
      _drawFlightMarkers(
        canvas,
        size,
        flights[window.flightIndex],
        time,
        scale,
      );
      if (isFaded) canvas.restore();
    }
    canvas.restore();
  }

  /// 타구 하나: 타석 > 타깃 모양 > 타깃 라벨
  void _drawFlightMarkers(
    Canvas canvas,
    Size size,
    BallFlight flight,
    Duration time,
    double scale,
  ) {
    if (markers.isTeeVisible && flight.points.isNotEmpty) {
      _shapePainter.drawTee(
        canvas,
        _toCanvasPosition(flight, flight.points.first.position, time, size),
        scale,
      );
    }
    final Offset? targetStored = flight.targetStoredPosition;
    if (!markers.isTargetVisible || targetStored == null) return;
    final Offset ground = _toCanvasPosition(flight, targetStored, time, size);
    _shapePainter.drawTarget(
      canvas,
      markers.targetShape,
      ground,
      scale * _targetDepthFactor,
    );
    final String? labelText = ShotMarkerTexts.toTargetLabelText(
      markers.targetLabel,
      distance: flight.targetDistance,
      displayUnit: distanceUnit,
      targetText: lookupDeviceLocalizations().videoTargetLabel,
    );
    if (labelText == null) return;
    _labelPainter.draw(
      canvas,
      text: labelText,
      style: markers.targetLabelStyle,
      anchorTop: ground.translate(
        0,
        -SceneMarkerShapePainter.targetHeightOf(
          markers.targetShape,
          scale * _targetDepthFactor,
        ),
      ),
      textScale: scale,
      isMirrored: isMirrored,
    );
  }

  /// 저장 좌표 > 지금 시각 프레임의 캔버스 위치
  static Offset _toCanvasPosition(
    BallFlight flight,
    Offset storedPosition,
    Duration time,
    Size size,
  ) {
    final Offset framePosition = flight.toFramePosition(storedPosition, time);
    return Offset(
      framePosition.dx * size.width,
      framePosition.dy * size.height,
    );
  }

  @override
  bool shouldRepaint(ShotMarkerPainter oldDelegate) =>
      !identical(oldDelegate.flights, flights) ||
      oldDelegate.markers != markers ||
      !listEquals(oldDelegate.windows, windows) ||
      oldDelegate.isMirrored != isMirrored ||
      oldDelegate.distanceUnit != distanceUnit;
}
