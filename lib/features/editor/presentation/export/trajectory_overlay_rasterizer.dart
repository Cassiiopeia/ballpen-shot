import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';

/// 겹침 그림 만들기: 편집 화면과 같은 TrajectoryPainter로 재생 시각의 궤적을 투명 PNG로 저장 (카메라 움직임도 같은 시각 기준)
/// 타구마다 painter를 겹쳐 그림, 좌우 반전이면 그림을 미리 뒤집음
class TrajectoryOverlayRasterizer implements OverlayFrameRasterizer {
  TrajectoryOverlayRasterizer({
    required this.flights,
    required this.style,
    required this.isFullPathVisible,
  });

  final List<BallFlight> flights;
  final TrajectoryStyle style;
  final bool isFullPathVisible;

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
    for (final BallFlight flight in flights) {
      if (flight.points.isEmpty) continue;
      TrajectoryPainter(
        curve: flight.curve,
        cameraMotion: flight.cameraMotion,
        virtualSpans: flight.virtualSpans,
        isExtrapolatedLandingReached: flight.isExtrapolatedLandingReached,
        isLandingEnd: flight.isLandingEnd,
        visibleUntil: flight.visibleUntil,
        style: style,
        readPosition: () => sampleTime,
        isFullPathVisible: isFullPathVisible,
        repaint: Listenable.merge(const <Listenable>[]),
      ).paint(canvas, size);
    }
    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = await picture.toImage(widthPixels, heightPixels);
    try {
      final ByteData? pngBytes = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (pngBytes == null) {
        throw const FormatException('overlay frame png encoding failed');
      }
      await File(filePath).writeAsBytes(
        pngBytes.buffer.asUint8List(
          pngBytes.offsetInBytes,
          pngBytes.lengthInBytes,
        ),
      );
    } finally {
      image.dispose();
      picture.dispose();
    }
  }
}
