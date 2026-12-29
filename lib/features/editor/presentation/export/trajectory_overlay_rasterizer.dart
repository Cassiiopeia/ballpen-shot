import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/editor/presentation/export/overlay_light_format_native.dart'
    if (dart.library.js_interop) 'package:ballpen_shot/features/editor/presentation/export/overlay_light_format_web.dart';
import 'package:ballpen_shot/features/editor/presentation/export/overlay_png_encoder.dart';
import 'package:ballpen_shot/features/shot_overlay/application/overlay_fade_window.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_window.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_number_window.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_scorecard_window.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_number_settings.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_marker_painter.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_number_painter.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_scorecard_painter.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_scorecard_placement.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';

/// 겹침 그림 만들기: 편집 화면과 같은 painter로 재생 시각의 표식·궤적·수치·스코어 표시를 투명 PNG로 저장 (카메라 움직임도 같은 시각 기준)
/// 표식(ShotMarkerPainter) 아래 > 타구마다 궤적 painter > 수치(ShotNumberPainter) > 스코어 표시(ShotScorecardPainter) 맨 위, 좌우 반전이면 그림을 미리 뒤집음 (라벨 글자는 바로)
class TrajectoryOverlayRasterizer implements OverlayFrameRasterizer {
  TrajectoryOverlayRasterizer({
    required this.flights,
    required this.style,
    required this.isFullPathVisible,
    this.markers = ShotMarkerSettings.hidden,
    this.distanceUnit = DistanceUnit.meter,
    ShotNumberSettings numbers = ShotNumberSettings.hidden,
    this.scorecard = ShotScorecard.empty,
    bool isOverlayMotionEnabled = true,
    this.visibleArea = const ui.Rect.fromLTWH(0, 0, 1, 1),
  }) : _scorecardWindow = ShotScorecardWindow.of(
         scorecard,
         isFadeEnabled: isOverlayMotionEnabled,
       ),
       _markerWindows = ShotMarkerWindow.windowsOf(flights),
       _numberWindows = ShotNumberWindow.windowsOf(
         flights,
         numbers,
         isCountingEnabled: isOverlayMotionEnabled,
       );

  final List<BallFlight> flights;
  final TrajectoryStyle style;
  final bool isFullPathVisible;
  final ShotMarkerSettings markers;
  // 거리 라벨 단위 (저장 시작 때 설정값)
  final DistanceUnit distanceUnit;
  final List<ShotMarkerWindow> _markerWindows;
  final List<ShotNumberWindow> _numberWindows;
  final ShotScorecard scorecard;
  final OverlayFadeWindow? _scorecardWindow;
  // 저장에 남는 영상 영역 (화면에 고정되는 판의 배치 기준)
  final ui.Rect visibleArea;

  @override
  Future<void> rasterizeToFile({
    required Duration sampleTime,
    required int widthPixels,
    required int heightPixels,
    required bool isMirrored,
    required String filePath,
  }) async {
    final ui.Size size = ui.Size(
      widthPixels.toDouble(),
      heightPixels.toDouble(),
    );
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final ui.Canvas canvas = ui.Canvas(recorder);
    if (isMirrored) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    ShotMarkerPainter(
      flights: flights,
      markers: markers,
      windows: _markerWindows,
      readPosition: () => sampleTime,
      isMirrored: isMirrored,
      distanceUnit: distanceUnit,
    ).paint(canvas, size);
    for (final BallFlight flight in flights) {
      if (flight.points.isEmpty) continue;
      TrajectoryPainter.flight(
        flight: flight,
        style: style,
        readPosition: () => sampleTime,
        isFullPathVisible: isFullPathVisible,
        repaint: Listenable.merge(const <Listenable>[]),
      ).paint(canvas, size);
    }
    ShotNumberPainter(
      flights: flights,
      windows: _numberWindows,
      markers: markers,
      readPosition: () => sampleTime,
      isMirrored: isMirrored,
      distanceUnit: distanceUnit,
      visibleArea: visibleArea,
    ).paint(canvas, size);
    ShotScorecardPainter(
      scorecard: scorecard,
      window: _scorecardWindow,
      readPosition: () => sampleTime,
      isMirrored: isMirrored,
      visibleArea: visibleArea,
      avoidedAreas: ShotScorecardAvoidedAreas(
        flights: flights,
        numberWindows: _numberWindows,
        markers: markers,
        distanceUnit: distanceUnit,
      ),
    ).paint(canvas, size);
    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = await picture.toImage(widthPixels, heightPixels);
    try {
      await File(filePath).writeAsBytes(await _encodePng(image));
    } finally {
      image.dispose();
      picture.dispose();
    }
  }

  /// 그림 > PNG: iOS 는 가볍게 직접 인코딩 (#550), 그 외는 Flutter 인코더 (같은 결과를 확인한 곳만 바꿈)
  Future<Uint8List> _encodePng(ui.Image image) async {
    final ui.ImageByteFormat? lightFormat =
        defaultTargetPlatform == TargetPlatform.iOS ? overlayLightFormat : null;
    final ByteData? bytes = await image.toByteData(
      format: lightFormat ?? ui.ImageByteFormat.png,
    );
    if (bytes == null) {
      throw const FormatException('overlay frame png encoding failed');
    }
    if (lightFormat == null) {
      return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
    }
    return encodeOverlayPng(
      bytes.buffer.asFloat32List(bytes.offsetInBytes, bytes.lengthInBytes ~/ 4),
      image.width,
      image.height,
    );
  }
}
